"""Keep the most recent completed desktop step available if the guest stalls."""
import os
from pathlib import Path
import shutil


def checkpoint(label, directory):
    if not os.environ.get('X64_REPORT'):
        return
    target = Path(os.environ['X64_REPORT'])
    (target/'stage.txt').write_text(label, encoding='utf-8')
    # Only this suite's selected synthetic screenshots. The host timer reads
    # the milestone, never file timestamps or the image itself.
    latest = max(directory.glob('*.png'), key=lambda f:f.stat().st_mtime_ns, default=None)
    if latest:
        shutil.copyfile(latest, target/'last-operation.png')
