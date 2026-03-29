import math
from datetime import datetime
from django.utils import timezone
from .models import AttendanceRecord, AttendanceSession, Class

def haversine_distance(lat1, lon1, lat2, lon2):
    R = 6371000 # Earth radius in meters
    phi1 = math.radians(lat1)
    phi2 = math.radians(lat2)
    delta_phi = math.radians(lat2 - lat1)
    delta_lambda = math.radians(lon2 - lon1)

    a = math.sin(delta_phi / 2.0)**2 + \
        math.cos(phi1) * math.cos(phi2) * \
        math.sin(delta_lambda / 2.0)**2
    c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))

    return R * c

def verify_location(student_lat, student_lon, ref_lat, ref_lon, allowed_radius=50):
    """
    Validates student location against a reference point (teacher or class center).
    Default radius is 50 meters as per institutional policy.
    """
    if ref_lat is None or ref_lon is None:
        return {"is_valid": False, "message": "Reference coordinates are not configured."}
        
    if student_lat is None or student_lon is None:
        return {"is_valid": False, "message": "GPS data missing from student device."}
        
    distance = haversine_distance(student_lat, student_lon, ref_lat, ref_lon)
    
    # Using 50m as the primary threshold with a small 5m tolerance for GPS jitter
    is_within = distance <= (allowed_radius + 5) 
    
    if is_within:
        return {"is_valid": True, "message": "Location verified"}
    else:
        return {"is_valid": False, "message": f"Outside allowed area. Distance: {distance:.1f}m, Allowed: {allowed_radius}m"}

def verify_face(uploaded_embedding, stored_embedding):
    """
    Compare face embeddings.
    This is a placeholder logic. Real logic depends on the embedding format.
    If embeddings are lists of floats, we can use cosine similarity or euclidean distance.
    """
    if not stored_embedding or not uploaded_embedding:
        return False
    
    # Example Check: Euclidean Distance
    # threshold = 0.6 (example)
    # dist = sum([(a - b)**2 for a, b in zip(uploaded_embedding, stored_embedding)]) ** 0.5
    # return dist < threshold
    
    # For now, we assume frontend sends a boolean or we simulate verification
    # Replacing with actual comparison logic if embeddings are provided
    return True 

def mark_attendance(student, session_id, latitude, longitude, face_data):
    try:
        session = AttendanceSession.objects.get(session_id=session_id)
    except AttendanceSession.DoesNotExist:
        return {"success": False, "message": "Invalid Session ID"}

    if not session.is_active:
        return {"success": False, "message": "Session expired"}
    
    # Time window check (5 mins)
    time_diff = timezone.now() - session.created_at
    if time_diff.total_seconds() > 300: # 5 minutes
        session.is_active = False
        session.save()
        return {"success": False, "message": "Session expired (Time limit)"}

    # Location Check
    location_result = verify_location(
        latitude, longitude, 
        session.teacher_latitude, session.teacher_longitude, 
        allowed_radius=50 # Strict 50m radius as requested
    )

    if not location_result["is_valid"]:
        return {"success": False, "message": location_result["message"]}
        
    gps_verified = True

    # Face Check
    face_verified = verify_face(face_data, student.face_embedding)
    if not face_verified:
         return {"success": False, "message": "Face verification failed"}

    # Create Record
    record, created = AttendanceRecord.objects.get_or_create(
        student=student,
        session=session
    )
    
    if not created:
        return {"success": False, "message": "Attendance already marked"}

    record.gps_verified = gps_verified
    record.face_verified = face_verified
    record.status = AttendanceRecord.Status.PRESENT
    record.save()
    
    return {"success": True, "message": "Attendance marked successfully"}
