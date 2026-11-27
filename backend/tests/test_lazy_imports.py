"""Step 2 test verifying heavy converter libraries stay lazy-loaded."""

import json
import subprocess
import sys


def test_api_startup_does_not_import_heavy_converter_libraries() -> None:
    """Creating the FastAPI app must not load heavy C-extension/data libraries."""
    probe_code = (
        "import json, sys; "
        "from app.core.config import Settings; "
        "from app.main import create_app; "
        "create_app(settings=Settings(_env_file=None)); "
        "heavy = ['PIL', 'pillow_heif', 'img2pdf', 'pikepdf', 'pypdf', 'fitz', "
        "'docx', 'pptx', 'pypandoc', 'pandas', 'numpy', 'xmltodict']; "
        "loaded = [m for m in heavy if m in sys.modules]; "
        "print(json.dumps(loaded))"
    )
    proc = subprocess.run(
        [sys.executable, "-c", probe_code],
        capture_output=True,
        text=True,
        check=True,
    )
    loaded_modules = json.loads(proc.stdout.strip())
    assert loaded_modules == []
