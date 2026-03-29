import os
from django.core.management.base import BaseCommand
from core.models import Class
from django.db import transaction

class Command(BaseCommand):
    help = 'Automatically advances the semester for all classes (Sem 1 -> Sem 2, Sem 2 -> Year+1)'

    def add_arguments(self, parser):
        parser.add_argument('--dry-run', action='store_true', help='Simulate the process without saving')

    def handle(self, *args, **options):
        dry_run = options['dry_run']
        
        classes = Class.objects.all()
        updated_count = 0

        with transaction.atomic():
            for cls in classes:
                old_state = f"Year {cls.year} Sem {cls.semester}"
                
                if cls.semester == 1:
                    cls.semester = 2
                else:
                    # Sem 2 -> Sem 1 of Next Year
                    cls.semester = 1
                    cls.year += 1
                
                new_state = f"Year {cls.year} Sem {cls.semester}"
                self.stdout.write(f"Updating {cls}: {old_state} -> {new_state}")
                
                if not dry_run:
                    cls.save()
                updated_count += 1

        self.stdout.write(self.style.SUCCESS(f'Successfully processed {updated_count} classes.'))
        if dry_run:
            self.stdout.write(self.style.WARNING('Dry run completed. No changes saved.'))
