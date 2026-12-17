"""Sprawdzenia zgodności przenośnego katalogu i konfiguracji wydania."""

import os
import plistlib
import re
import subprocess
import sys
from pathlib import Path

import pytest


ROOT = Path(__file__).resolve().parents[2]


def _books(source: str, pattern: str) -> list[tuple[str, str, str]]:
    books = re.findall(pattern, source)
    if not books or len({book[0] for book in books}) != len(books):
        raise ValueError("Katalog musi zawierać księgi o niepowtarzalnych kodach.")
    return books


WINDOWS = r'new BibleBook\("([^"]+)", "([^"]+)", (true|false)\)'
IOS = r'Book\(code: "([^"]+)", name: "([^"]+)", newTestament: (true|false)\)'


def test_katalog_bez_zmiany_kolejnosci_i_pisowni() -> None:
    """Porównuje wszystkie 73 kody, nazwy i testamenty ze źródłem Windows."""
    original = _books((ROOT / "DostepnaBiblia.cs").read_text("utf-8-sig"), WINDOWS)
    port = _books((ROOT / "ios/App/Book.swift").read_text("utf-8"), IOS)
    assert len(original) == 73
    assert port == original


@pytest.mark.parametrize("source", ["", 'new BibleBook("A", "B", false)' * 2])
def test_odrzuca_brak_lub_powtorzenie_ksiegi(source: str) -> None:
    """Pusty albo zdublowany katalog nie może przejść cichego porównania."""
    with pytest.raises(ValueError, match="Katalog"):
        _books(source, WINDOWS)


def test_dystrybucja_bez_wysylki() -> None:
    """Eksportuje dla podanego zespołu, nie zleca wysyłki do Apple."""
    options = plistlib.loads((ROOT / "ios/ExportOptions.plist").read_bytes())
    assert options["destination"] == "export"
    assert options["method"] == "app-store-connect"
    assert options["teamID"] == "9N975WV782"


def test_kontrolki_wyboru_bez_menu() -> None:
    """Pilnuje, żeby dla list nie wróciło menu kontekstowe."""
    files = (ROOT / "ios/App").glob("*.swift")
    code = "\n".join(path.read_text("utf-8") for path in files)
    assert "UIMenu(" not in code
    assert "showsMenuAsPrimaryAction" not in code
    assert 'class BookSlider: ChoiceSlider' in code
    assert 'BookSlider("Wybierz księgę")' in code
    for label in ("Część liturgii", "Co chcesz czytać",
                  "Wybierz rozdział", "Kategoria cytatu"):
        assert f'ChoiceSlider("{label}")' in code


def test_wylacznik_z_polem_obok_jednego_suwaka() -> None:
    """Pole własnej wartości nie może zależeć od ostatniej pozycji suwaka."""
    code = (ROOT / "ios/App/SleepTimer.swift").read_text("utf-8")
    assert "class MinuteSlider: ChoiceSlider" in code
    assert code.count("addChoice(") == 1
    assert "stride(from: 5, through: 120, by: 5)" in code
    assert "Wpisz własną liczbę minut" in code
    assert "custom.isHidden" not in code
    assert "Inna liczba minut" not in code
    slider = code.index("addChoice(duration)")
    field = code.index("addControl(custom, to: choices)")
    toggle = code.index('addSwitch(countdown, label: "Odliczanie")')
    assert slider < field < toggle
    assert "let countdown = UISwitch()" in code


def test_czytanie_bez_powtornego_wyboru_na_ios() -> None:
    """Rozróżnia przyciski formularza, cichy tekst i odsłuch na żądanie."""
    app = ROOT / "ios/App"
    for path in ("LiturgyScreen.swift", "OtherScreens.swift"):
        source = (app / path).read_text("utf-8")
        assert source.index('button("Czytaj")') < source.index('button("Posłuchaj")')
    reader = (app / "FormScreen.swift").read_text("utf-8")
    assert '"Czytaj na głos"' not in reader
    assert "case .text: focus = textView" in reader
    assert "case .reminder: focus = dateHeading" in reader


def test_czytnik_minuty_i_rozdzialy_na_ios() -> None:
    """Ćwiczy kod iOS bez internetu, z wartościami granicznymi i uszkodzonymi danymi."""
    destination = os.environ.get("BIBLIA_TEST_DESTINATION")
    if sys.platform != "darwin" or not destination:
        pytest.skip("Potrzebny Mac i BIBLIA_TEST_DESTINATION.")
    cases = (
        "ReadingsTests/testTekstBezOdtwarzaczaICytatNaZadanie",
        "ReadingsTests/testWczorajszePrzypomnienieZInnejKartyOtwieraDzisiaj",
        "ReadingsTests/testUplywCzasuWTrakciePobierania",
        "ReadingsTests/testSpoznioneSluchaniePoZmianieKartyLubWyboru",
        "SpeechTests/testWpisaneMinutyIRuchSuwaka",
        "SpeechTests/testCzasWlasnyIAnulowanie",
        "ReadingsTests/testListaOdJedynkiCalyTekstIPowrot",
        "ReadingsTests/testNiepelnaKsiegaIAnulowanie",
        "ReadingsTests/testNumerRozdzialuPrzedPierwszymWersetem",
        "ReadingsTests/testLukaJeremiaszaINieznaneBraki",
        "ReadingsTests/testOstatniRozdzialRodzaju",
        "ReadingsTests/testOznaczeniaWersetowLamentacji",
    )
    run = subprocess.run(
        [
            "xcodebuild", "-project", "dostepna biblia.xcodeproj",
            "-scheme", "dostepna biblia", "-destination", destination,
            "-derivedDataPath", "build/Derived",
            "-disableAutomaticPackageResolution",
            "-parallel-testing-enabled", "NO",
            *(f"-only-testing:dostepna biblia - testy/{case}" for case in cases),
            "test",
        ],
        cwd=ROOT / "ios", capture_output=True, check=False, text=True, timeout=600,
    )
    output = run.stdout + run.stderr
    assert run.returncode == 0, output[-6000:]
    for case in cases:
        assert case.split("/")[1] + "]' passed" in output, output[-6000:]
