import io
from reportlab.lib import colors
from reportlab.lib.pagesizes import portrait, A4
from reportlab.platypus import SimpleDocTemplate, Table, TableStyle, Paragraph, Spacer, PageBreak
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from datetime import datetime, date
from django.utils import timezone
from .models import AttendanceSession, AttendanceRecord
from accounts.models import StudentProfile
import os

def generate_attendance_pdf(teacher, class_group_id, subject_id, start_date, end_date):
    """
    Generates an "Internal Mark (Display)" style PDF attendance report.
    """
    buffer = io.BytesIO()
    # Using A4 Portrait to match the image format
    doc = SimpleDocTemplate(buffer, pagesize=A4, rightMargin=40, leftMargin=40, topMargin=40, bottomMargin=60)
    elements = []
    
    styles = getSampleStyleSheet()
    
    # Custom Styles
    title_style = ParagraphStyle('TitleStyle', parent=styles['Title'], fontSize=12, alignment=1, spaceAfter=2, fontWeight='Bold')
    sub_info_style = ParagraphStyle('SubInfo', parent=styles['Normal'], fontSize=9, alignment=1, spaceAfter=2, fontWeight='Bold')
    table_text_style = ParagraphStyle('TableText', parent=styles['Normal'], fontSize=8, alignment=0)
    footer_text_style = ParagraphStyle('FooterText', parent=styles['Normal'], fontSize=9, alignment=0)
    footnote_style = ParagraphStyle('Footnote', parent=styles['Normal'], fontSize=7, alignment=1)

    # ── 1. Fetch Data ──
    sessions = AttendanceSession.objects.filter(
        class_group_id=class_group_id,
        subject_id=subject_id,
        teacher=teacher,
        session_date__range=(start_date, end_date)
    ).order_by('session_date')
    
    students = StudentProfile.objects.filter(class_group_id=class_group_id).select_related('user').order_by('user__reg_no')
    
    # Metadata
    class_obj = sessions.first().class_group if sessions.exists() else None
    if not class_obj:
        from .models import Class
        class_obj = Class.objects.select_related('department').get(id=class_group_id)
        
    subject_obj = sessions.first().subject if sessions.exists() else None
    if not subject_obj:
        from .models import Subject
        subject_obj = Subject.objects.get(id=subject_id)
        
    prog_name = f"{class_obj.program} {class_obj.department.name}" if class_obj else "MSc Computer Science"
    batch_name = f"{class_obj.program}S {class_obj.year}" if class_obj else "MSCS 2024"
    course_name = f"{subject_obj.code} - {subject_obj.name.upper()}" if subject_obj else "COURSE NAME"

    # ── 2. Header (Matching the Image) ──
    elements.append(Paragraph("INTERNAL MARK (DISPLAY)", title_style))
    elements.append(Paragraph(f"Programme: {prog_name} Batch: {batch_name}", sub_info_style))
    elements.append(Paragraph(f"Course: {course_name}", sub_info_style))
    elements.append(Spacer(1, 10))

    # ── 3. Table Construction ──
    # Columns: SN, Reg. No, Name, ATT (Total Present), ABS (Absence), % (Percentage), Remarks
    table_header = ["SN", "Reg. No", "Name", "ATT", "ABS", "%", "Remarks"]
    data = [table_header]
    
    # Map (student_id, date) -> status for calculation
    records = AttendanceRecord.objects.filter(session__in=sessions).select_related('student', 'session')
    status_map = {}
    for r in records:
        status_map[(r.student_id, r.session.session_date)] = r.status

    dates = [s.session_date for s in sessions]
    
    for idx, student in enumerate(students, 1):
        p_count = 0
        a_count = 0
        for d in dates:
            status = status_map.get((student.id, d), 'ABSENT')
            if status == 'PRESENT':
                p_count += 1
            else:
                a_count += 1
        
        total = p_count + a_count
        pct = (p_count / total * 100) if total > 0 else 0
        
        row = [
            str(idx),
            student.user.reg_no,
            student.user.name or student.user.reg_no,
            str(p_count),
            str(a_count),
            f"{round(pct, 1)}%",
            "" # Remarks column as seen in image
        ]
        data.append(row)

    # Column Widths (A4 is approx 595 points wide)
    # Margins 40+40 = 80. Content = 515.
    # SN(30), RegNo(90), Name(215), ATT(40), ABS(40), %(40), Rem(60)
    col_widths = [30, 90, 215, 35, 35, 40, 70]
    
    table = Table(data, colWidths=col_widths, repeatRows=1)
    
    table_style = TableStyle([
        ('GRID', (0, 0), (-1, -1), 0.5, colors.black),
        ('FONTNAME', (0, 0), (-1, 0), 'Helvetica-Bold'),
        ('FONTSIZE', (0, 0), (-1, 0), 9),
        ('ALIGN', (0, 0), (2, -1), 'LEFT'),  # SN, RegNo, Name left aligned
        ('ALIGN', (3, 0), (-1, -1), 'CENTER'), # Numbers central
        ('VALIGN', (0, 0), (-1, -1), 'MIDDLE'),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 4),
        ('TOPPADDING', (0, 0), (-1, -1), 4),
    ])
    table.setStyle(table_style)
    elements.append(table)
    
    # ── 4. Footer Summary & Signatures ──
    elements.append(Spacer(1, 40))
    
    # Signature Section
    elements.append(Paragraph(f"Faculty: {teacher.name}", footer_text_style))
    elements.append(Spacer(1, 20))
    
    sig_data = [
        ["Signature", "", "Signature"]
    ]
    sig_table = Table(sig_data, colWidths=[200, 115, 200])
    sig_table.setStyle(TableStyle([
        ('FONTSIZE', (0, 0), (-1, -1), 9),
        ('ALIGN', (0, 0), (0, 0), 'LEFT'),
        ('ALIGN', (2, 0), (2, 0), 'RIGHT'),
    ]))
    elements.append(sig_table)
    
    elements.append(Spacer(1, 15))
    elements.append(Paragraph("________________________________________________________________________________________________________", footnote_style))
    elements.append(Paragraph("SV: Seminar/Viva, ASG: Assignment, ATT: Attendance", footnote_style))
    
    # Farook College Footer (Simplified to match image)
    elements.append(Spacer(1, 40))
    college_footer = "Controller of Examinations, Farook College :: Mark Verification Report -> Page 1 / 1"
    elements.append(Paragraph(college_footer, ParagraphStyle('CollFoot', parent=styles['Normal'], fontSize=8, alignment=1, textColor=colors.grey)))

    doc.build(elements)
    pdf_bytes = buffer.getvalue()
    buffer.close()
    return pdf_bytes
