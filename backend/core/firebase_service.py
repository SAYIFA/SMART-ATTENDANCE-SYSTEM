import firebase_admin
from firebase_admin import credentials, messaging
from django.conf import settings
import os

# Path to your firebase service account key
# BEYOND_SCOPE: User must provide this file
CRED_PATH = os.path.join(settings.BASE_DIR, 'firebase-sdk.json')

if os.path.exists(CRED_PATH):
    cred = credentials.Certificate(CRED_PATH)
    firebase_admin.initialize_app(cred)

def send_push_notification(fcm_token, title, body, data=None):
    """
    Sends a push notification using Firebase Cloud Messaging.
    """
    if not os.path.exists(CRED_PATH):
        print(f"Firebase Credentials not found. Skipping notification to {fcm_token}")
        return

    message = messaging.Message(
        notification=messaging.Notification(
            title=title,
            body=body,
        ),
        data=data or {},
        token=fcm_token,
    )

    try:
        response = messaging.send(message)
        print('Successfully sent message:', response)
    except Exception as e:
        print('Error sending message:', e)

def notify_qr_generated(class_group, session_id):
    """
    Notify all students in a class that a QR code has been generated.
    """
    # In a real app, you'd fetch student FCM tokens from their profiles
    # For now, we fetch student profiles in the class that have a token (if we add to model)
    # students = class_group.students.filter(user__fcm_token__isnull=False)
    # for student in students:
    #     send_push_notification(student.user.fcm_token, "Attendance Started", "Scan the QR code now!")
    pass

def notify_attendance_marked(user, status="PRESENT"):
    """
    Notify the student that their attendance has been recorded.
    """
    # send_push_notification(user.fcm_token, "Attendance Recorded", f"Status: {status}")
    pass
