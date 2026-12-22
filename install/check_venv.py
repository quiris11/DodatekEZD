"""Check that the DodatekEZD venv contains everything the add-in imports.

Run by the setup scripts right after installing packages, so that a broken
environment is reported during setup and not on the first ezd:// link.
Exit code 0 = OK, 1 = something is missing.
"""
import importlib
import sys

# import name -> package in requirements.txt
MODULES = {
    "pikepdf": "pikepdf",
    "zeep": "zeep",
    "pkcs11": "python-pkcs11",
    "watchdog": "watchdog",
    "cryptography": "cryptography",
    "docx": "python-docx",
    "odf": "odfpy",
    "striprtf": "striprtf",
    "pandas": "pandas",
    "openpyxl": "openpyxl",
    "xlrd": "xlrd",
    "pymupdf": "pymupdf",
    "PIL": "Pillow",
    "truststore": "truststore",
    "lxml": "lxml (dependency of zeep)",
    "requests": "requests (dependency of zeep)",
}

version = f"{sys.version_info.major}.{sys.version_info.minor}"
problems = []

try:
    import tkinter  # noqa: F401  (PIN and confirmation dialogs)
except Exception as exc:
    problems.append(
        f"tkinter: {exc}\n"
        f"    Install Tk support for Python {version}:\n"
        f"      macOS:         brew install python-tk@{version}\n"
        f"      Debian/Ubuntu: sudo apt install python3-tk\n"
        f"      Fedora/RHEL:   sudo dnf install python3-tkinter"
    )

for module, package in MODULES.items():
    try:
        importlib.import_module(module)
    except Exception as exc:
        problems.append(f"{module} (package: {package}): {exc}")

if problems:
    print(f"ERROR: the add-in environment (Python {version}) is incomplete:")
    for problem in problems:
        print(f"  - {problem}")
    sys.exit(1)

print(f"      ✓ All add-in modules import correctly (Python {version}).")
