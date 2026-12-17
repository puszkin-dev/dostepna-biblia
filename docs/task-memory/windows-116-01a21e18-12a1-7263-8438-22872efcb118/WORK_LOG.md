# Dziennik postępu

17.12.2026 — Windows i Mac na fc4eb28; iPhone 17 Pro widoczny, Xcode 27.2. Poprzedni rejestr pozostaje zamknięty. Brakuje całości, odliczania i lokalnych zapisów mowy systemowej. Eleven Labs ma już pozycję w MP3.

17.12.2026 — Pierwszy etap: 11 zaliczonych testów na iPhonie (Win116a/b), kompilacja dla SE. Serwis zgłosił limit 429 z Retry-After: 300. Ponowienie pobierania w tej samej księdze wykorzystuje gotowe rozdziały.

17.12.2026 — Win116c: wygasła autoryzacja automatyzacji. Win116d: ruch do końca ścieżki wybrał przedostatnią pozycję; test uściślony. Win116e: odczytano rzeczywistą mowę VoiceOver, otwarto cały List Judy i werset bez 429. Windows pytest: 9 zaliczonych, 8 tylko dla Maca.

17.12.2026 — Etap księgi 3f64992 zsynchronizowano na ios. Drugi etap: wspólny wyłącznik (w tym w czytniku i podczas pobierania), regulacje czasu i natywny przełącznik. Jeden zapis z tekstem, pozycją i parametrami wyboru, wspólny dla lektora systemowego i Eleven Labs. Przejście do właściwej karty następuje dopiero po aktywacji.

17.12.2026 — Win116h: 60,33 s do zauważenia przycisku „Wznów”, restart i odtworzenie. Win116i: test oczekiwał małej litery w słowie „Przełącznik”; porównanie roli niezależnie od wielkości liter. Win116j: przełącznik, 20 → 21 min, psalm, Księga Rut i plik. Win116k: Rdz 50, sterowanie, tło i zmiana karty. Win116light, AXfinal i SEplus: analiza zrzutów obu motywów, duży tekst, przewijanie, audyty i przejście przez pięć kart. Dodano podpis drugiej regulacji. Przy największym rozmiarze przełączniki ustawiają się pod podpisem.

17.12.2026 — Win116L ujawnił zakończenie procesu przy odczycie zegara AVAudioPlayerNode przed podłączeniem. Osłonięto zegar i zatrzymywanie, zablokowano przejście do następnego fragmentu w pauzie. Win116m: MP3 bez nowego zlecenia i trzy próby interfejsu przeszły, lecz okno testu opóźnionej odpowiedzi nie zdążyło dołączyć widoku. Wymuszono układ okna i sprawdzenie obecności przed próbą. Win116n: 49 testów natywnych bez błędów, w tym obie próby opóźnień i lista wersetów. pytest: Windows 9 zaliczonych, 8 pominiętych; Mac 17 zaliczonych.

17.12.2026 — Win116n: wszystkie 49 prób w aplikacji oraz trzy próby interfejsu na telefonie poprawne. Win116SEend: pięć kart, wiersze wersetów, duży tekst i wyłącznik. Podczas odbioru odnotowano odczyt samej liczby przy regulacji numerowanego rozdziału. Do uściślenia w ramach R-002 i R-008.
