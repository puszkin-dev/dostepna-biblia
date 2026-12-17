# Dziennik postępu

17.12.2026 — Windows oraz Mac 8c65eca, na Macu osobna zmiana licznika 6 na 7. Podgląd origin/main 439fe2c bez nowych zmian. Wspólny TextScreen ustawiał fokus na sterowaniu niezależnie od wybranej akcji.

17.12.2026 — Zsynchronizowano licznik 1.1 (7) z Maca w 95ff272. Zmiany czytnika i testów. Czytaj7a: 55/55 na telefonie. Test powrotu w trakcie banera do ponowienia; poprawiono oczekiwanie na odsłonięcie nawigacji. Na SE w teście wczorajszego przypomnienia zmiana karty trwała jeszcze w momencie otwarcia, teraz próba czeka na zakończenie przejścia. Po zmianie 27/27 w Czytaj7pytest2. Przejrzano zrzuty jasne i ciemne SE.

17.12.2026 — Test obu kart po zmianie części i z zapisanym miejscem Rdz 50 zaliczony. Czytaj7baner: w cytacie VoiceOver podał przycisk, potem List do Filipian. Drugi przebieg na SE (Czytaj7se2) z kontrastem i największym tekstem pomyślny. Czytaj7pytest3: ponownie 27/27.

17.12.2026 — Czytaj7baner: prawdziwe przypomnienie wróciło do aplikacji, lecz w próbie mowy padła sama nazwa aplikacji zamiast daty. Dodano jawny element nagłówka i jeden warunkowy powrót do niego przy braku fokusu; próby Czytaj7se3 i Czytaj7pytest4 zaliczone. Sprawdzono zamykanie odstępu po zegarze i dodano próbę zachowania pozycji po cichym odczycie. Czytaj7ui: ponowiony powrót z Liturgii zaliczony.

17.12.2026 — Czytaj7ui 8/8 na telefonie, w tym wznowienie po restarcie i wystąpienie wyłącznika tylko przy słuchaniu w otwartej liturgii. Czytaj7se4: 3/3 na symulatorze. Sprawdzono rzeczywiste zrzuty obu urządzeń, na iPhonie tekst, lektor i cytat. Czytaj7pytest5: 27/27 na Macu. Na Windowsie 11 zaliczonych, 16 pominiętych.

17.12.2026 — Czytaj7baner2: panel mowy na zrzucie pokazał datę z cechą nagłówka mimo braku daty w odczycie testowym. Zrezygnowano z ponownego ustawiania fokusu, pozostawiając jawny nagłówek. Czytaj7baner3: o 19:07 prawidłowe wejście z banera z innej karty, odczyt daty, gesty w obu kierunkach, Posłuchaj, treść, start po dwukrotnym stuknięciu i stop. Czytaj7start o 19:10: poprawne otwarcie przypomnienia także przy zamkniętym programie. Sprawdzono zrzuty obu wejść. Czytaj7ostatnie 55/55 na telefonie, Czytaj7pytest6 27/27 na Macu. Wydanie 1.1 (7) podpisane, zweryfikowane, po próbach zainstalowane i uruchomione ponownie na iPhonie. Pliki aplikacji, instrukcji i testów zgodne na obu komputerach. Podgląd origin/main 439fe2c bez nowych zmian.
