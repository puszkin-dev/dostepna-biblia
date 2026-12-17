# Windows 1.1.6 → iOS

17.12.2026, właściciel: przenieść na iOS wszystkie nowości Windows wskazane przez Grzegorza Przystupę. Ustalić zakres samodzielnie z repozytorium. Nowe zlecenie po wydaniu 1.0, bez wznawiania rejestracji. Obowiązują zasady Agent.md, w tym synchronizacja wyłącznie ios.

Źródło zakresu: pełna różnica DostepnaBiblia.cs i Dokumentacja.txt między 2f450d8 i 439fe2c, w tym poprawki po pierwszych implementacjach. Natywne odpowiedniki zamiast mechanizmów WinForms, NVDA i SAPI.

R-001 — Porównać cały przyrost Windows od ostatniego sprawdzenia; nie ruszać main. (Kod i dokumentacja 2f450d8..439fe2c, siedem commitów.)

R-002 — Całość domyślna, wstęp i rozdziały, stabilny fokus i przejście na żądanie. (d83df80, df49264, ef377f8)

R-003 — Pobieranie kolejno z postępem; czytanie, odsłuch, numeracja i eksport jednej księgi lub listu, błędy. (d83df80)

R-004 — Jeden wyłącznik: obie karty, wybór 15/30/45/60/90/120 lub własne minuty, koniec, zmiana, anulowanie, wyłączenie. (7f732ea)

R-005 — Upływ czasu wstrzymuje, nie kasuje miejsca; pauza i zmiana materiału nie wyłączają licznika. Bez spóźnionego startu. (24b0774, 65f139e)

R-006 — Jeden zapis lokalny: pauza, zamknięcie i restart, pozycja głosu i tekst. Zatrzymanie lub koniec usuwa. Zgodność z Eleven Labs. (65f139e)

R-007 — Wznów ostatnie czytanie z tytułem w Liturgii, właściwa karta i wybory, bez samoczynnego startu i ponownego pobrania treści. (65f139e)

R-008 — Sprawdzić VoiceOver, układ, urządzenie, regresje, zaktualizować instrukcję, mapę i wskazówki dla testerów. Zachować 1.0 (7), bez publikacji. (Zasady projektu i iOS)

17.12.2026 — R-002, R-004, R-008: zachować dotychczasowe karty i regulacje bez menu kontekstowych. Do stanów włączone/wyłączone zwykły przełącznik iOS. W wyłączniku: gotowe czasy i własne minuty regulacją, dodatkowo wpisywanie liczby; przełącznik zamiast dwóch przycisków Windows.
