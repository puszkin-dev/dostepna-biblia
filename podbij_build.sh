#!/bin/sh
# Zwiększa tylko numer kompilacji dla wszystkich targetów iOS, zachowując wersję.
set -eu
cd "$(dirname "$0")/ios"
exec /usr/bin/python3 - "$@" <<'PY'
import fcntl
import os
import re
import sys
import tempfile
from pathlib import Path

if sys.argv[1:] not in ([], ["--obecny"]):
    sys.exit("Użycie: podbij_build.sh [--obecny]")
config = Path("Build.xcconfig")
try:
    # Blokujemy katalog, a nie podmieniany plik: dwie rezerwacje nie zgubią numeru.
    directory = os.open(".", os.O_RDONLY)
    fcntl.flock(directory, fcntl.LOCK_EX)
    value = re.fullmatch(
        r"MARKETING_VERSION = ([0-9]+\.[0-9]+(?:\.[0-9]+)?)\n"
        r"CURRENT_PROJECT_VERSION = ([1-9][0-9]*)\n?",
        config.read_text(encoding="utf-8"),
    )
    if value is None:
        sys.exit("Niepoprawny licznik lub wersja w Build.xcconfig; nie zmieniono numeru.")
    version, current = value.groups()
    if sys.argv[1:]:
        print(current)
        sys.exit(0)
    number = int(current) + 1
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=".", delete=False) as temporary:
        try:
            temporary.write(f"MARKETING_VERSION = {version}\n")
            temporary.write(f"CURRENT_PROJECT_VERSION = {number}\n")
            temporary.flush()
            os.fchmod(temporary.fileno(), config.stat().st_mode & 0o777)
            os.fsync(temporary.fileno())
            os.replace(temporary.name, config)
        finally:
            Path(temporary.name).unlink(missing_ok=True)
    print(number)
except (OSError, ValueError) as error:
    sys.exit(f"Nie udało się podbić numeru kompilacji: {error}")
PY
