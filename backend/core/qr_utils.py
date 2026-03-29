"""
core/qr_utils.py
================
QR code generation utilities for attendance sessions.
"""

import qrcode
import io
import base64
from PIL import Image


def generate_qr_code(session_id, return_format='base64'):
    """
    Generate QR code for an attendance session.
    
    Args:
        session_id (str): The unique session identifier
        return_format (str): 'base64' or 'bytes'
    
    Returns:
        str or bytes: QR code as base64 string or raw bytes
    """
    # Create QR code instance
    qr = qrcode.QRCode(
        version=1,  # Size of QR code (1-40, 1 is smallest)
        error_correction=qrcode.constants.ERROR_CORRECT_L,
        box_size=10,  # Size of each box in pixels
        border=4,  # Border thickness
    )
    
    # Add session_id data to QR code
    qr.add_data(session_id)
    qr.make(fit=True)
    
    # Create QR code image
    img = qr.make_image(fill_color="black", back_color="white")
    
    # Convert to bytes
    buffer = io.BytesIO()
    img.save(buffer, format='PNG')
    buffer.seek(0)
    
    if return_format == 'base64':
        # Convert to base64 for JSON response
        img_base64 = base64.b64encode(buffer.read()).decode('utf-8')
        return f"data:image/png;base64,{img_base64}"
    else:
        return buffer.getvalue()


def generate_qr_url(session_id):
    """
    Generate a shareable URL that contains the session_id.
    This can be used for web-based attendance as well.
    
    Args:
        session_id (str): The unique session identifier
    
    Returns:
        str: URL containing the session_id
    """
    base_url = "https://yourapp.com/attendance"  # Replace with your Flutter deep link
    return f"{base_url}?session_id={session_id}"
