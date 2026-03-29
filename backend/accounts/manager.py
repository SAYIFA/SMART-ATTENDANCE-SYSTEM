from django.contrib.auth.models import BaseUserManager

class UserManager(BaseUserManager):

    def create_user(self, reg_no, role, password=None):
        if not reg_no:
            raise ValueError("User must have a registration number")

        user = self.model(
            reg_no=reg_no,
            role=role,
        )
        user.set_password(password)
        user.save(using=self._db)
        return user

    def create_superuser(self, reg_no, role='admin', password=None):
        user = self.create_user(
            reg_no=reg_no,
            role=role,
            password=password,
        )
        user.is_staff = True
        user.is_superuser = True
        user.save(using=self._db)
        return user
