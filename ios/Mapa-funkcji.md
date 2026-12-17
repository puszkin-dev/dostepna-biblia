# Mapa parytetu Windows → iPhone

Punkt odniesienia: DostepnaBiblia.cs, Dokumentacja.txt i projekt Windows 1.1.1. Kolumna „Sprawdzenie” wskazuje próbę, a nie domyślnie sukces; wynik konkretnego przebiegu podaje raport zadania. Inwentaryzację źródła wykonano przed pisaniem portu; tę tabelę utrwalono po pierwszej implementacji, po doprecyzowaniu właściciela.

| Funkcja lub zachowanie Windows | Odpowiednik iOS | Stan | Sprawdzenie |
|---|---|---|---|
| Start na liturgii; data lokalna, cała liturgia | Pierwsza z pięciu kart; kalendarz gregoriański; polskie nazwy | Przeniesione | Telefon: mowa na otwarciu, próba gestów |
| Pasek zakładek; Ctrl+Tab, strzałki, Tab/Shift+Tab | UITabBarController, gesty VO, systemowa nawigacja klawiatury, Ctrl+Tab i Ctrl+Shift+Tab | Dostosowane, nie emulujemy WinForms ani NVDA | Stan zaznaczenia i liczba kart: test UI i mowy. Fizycznej klawiatury nie użyto |
| Alt+strzałka, Enter, Spacja na liście Windows | Bez rozwijania — gest góra/dół zmienia wartość, dwukrotne stuknięcie uruchamia akcję | Dostosowane na życzenie | Test regulacji na urządzeniu |
| Dzień, miesiąc i rok, zakres od 2000 do następnego roku; skrócenie 31. dnia | Trzy natywne kolumny: miesiąc, dzień, rok; dostosowanie do 28, 29, 30, 31 dni | Przeniesione | testKalendarz, testPiecKartIRegulacje, mowa VO |
| Sześć części, kilka czytań tego samego rodzaju, nagłówki wariantów i Mszy | Suwak części; czytania dzielone według nagłówków | Przeniesione | testCzesci, testWszystkieCzesciLiturgii |
| Windows 1.1.3: Boże Narodzenie, Wielka Sobota, usunięcie nieczynnych wskazówek | Te same daty i części na dotychczasowym suwaku; dodatkowy lekcjonarz tylko dla brakujących Mszy. Przy awarii zachowujemy dostępne teksty | Przeniesione | testSwietaNaZywychDanych, testBrakCzytanWielkiejSoboty, testBrakJednejMszyNieKasujePozostalych, testEwangelieNarodzeniaZVoiceOver |
| Kalendarz miesięczny, weryfikacja adresu, brak daty/sekcji lub zmiana układu | HTTPS, sprawdzanie ścieżki dnia, komunikaty po polsku | Przeniesione | testBrakiIDaneBledne, testCzesci |
| Czytania na żądanie; domyślny przycisk Czytaj | Systemowy przycisk i osobny ekran czytania | Przeniesione z inną prezentacją | testCzytanieIZapisLiturgii |
| Cała Biblia / Stary / Nowy Testament; 73 księgi w kolejności oryginału | Suwaki zakresu i księgi | Przeniesione | testKatalog i porównanie każdej pozycji z C# w pytest |
| Lista rozdziałów, dawniej domyślny wstęp 0 (od 1.1.6 „Całość”), pamięć podręczna, zmiana księgi w trakcie pobierania | Suwak rozdziałów, pamięć sesji, anulowanie starego żądania; ponowienie po awarii | Przeniesione | testBiblia, testRozdzialyIWstep; anulowanie: przegląd kodu |
| Krótkie księgi, wspólny wstęp Jana, Rdz 49–50; pominięcie przypisów i inicjałów | Osobne reguły źródła w BibleService | Przeniesione | Próby na kontrolnych danych i w żywym serwisie |
| Losowanie z pięciu kategorii, odsyłacz, przekład; ponowienie, zapis i powrót | Suwak kategorii i oddzielne przyciski akcji, bez listy akcji | Przeniesione | testCytat, testKategorieCytatow, testLosowanieIPowrot |
| Pole frazy, Enter i Szukaj, frazy wielowyrazowe, puste dane | UITextField, akcja klawiatury Szukaj, bezpieczne kodowanie zapytania, alert | Przeniesione | testPaginacja, testWyszukiwanie, testStronyIPustaFraza |
| Stronicowanie poprzednia/następna, fraza i numer strony, brak wyników | Linki źródłowe, przyciski zależne od dostępności, nazwa bieżącego eksportu | Przeniesione | testWyszukiwanie, testStronyIPustaFraza |
| Pole tekstowe tylko do odczytu, kursor na początku, zaznaczanie, kopiowanie | UITextView z selekcją; pokrętło VoiceOver zamiast komend NVDA; systemowy powrót | Przeniesione z inną nawigacją | Wejście w tekst: testy UI. Kopiowanie: zachowanie UIKit, nie test schowka |
| TXT: polskie znaki, proponowana nazwa, wybór folderu, anulowanie, komunikat, źródło | UIDocumentPicker, UTF-8; liturgia i rozdział także bez Czytaj; cytat i wyniki po pobraniu | Przeniesione | Próba UI eksportu; skład treści potwierdzają testy źródła |
| Sieć, błędy pobrania i zapisu, stan oczekiwania, blokada podwójnej akcji, brak kradzieży fokusu z innej karty | Stan na ekranie, komunikat VO lub alert; blokada akcji, kontrola widoczności | Przeniesione | Próby błędnych danych; osobny komunikat dla HTTP 429 |
| Ustawienia, konta, zakładki użytkownika, lokalna pełna Biblia, hurtowy eksport | W oryginale ich nie ma. Na iOS jest karta ustawień syntezy, wielkości tekstu i informacji o programie. Pozostałych wymienionych funkcji nie dodawano | Rozszerzenie zakresu | Test ustawień, resetu i ponownego uruchomienia |
| Paczka Windows zawiera środowisko .NET | Natywna aplikacja iOS; biblioteka parsera w produkcie, bez instalowania zależności przez użytkownika | Dostosowane | Archiwum Release i eksport IPA |

## Wynik pierwotnego audytu portu (przed dodaniem piątej karty i syntezy)

| Ścieżka | Wynik i zakres potwierdzenia |
|---|---|
| Start i data | Na fizycznym iPhonie odczytano miesiąc, dzień i rok w tej kolejności. Każdy z trzech gestów zmienił wartość i pozwolił wrócić. Wybór 31 stycznia → luty 2024 → zmiana na rok 2025 dał kolejno 29 i 28. |
| Pasek kart | Usługa VoiceOver podała cztery nazwy oraz pozycje „1 z 4” do „4 z 4”. Podwójne stuknięcie przełączyło ekran; zaznaczenie pierwszej karty było obecne w mowie. |
| Wybory z list | Mowa: „Część liturgii Cała liturgia regulacja”; gest w górę „Pierwsze czytanie”, w dół „Cała liturgia”. Kategorie i zakres również odczytane jako regulacje. Brak UIMenu w produkcie sprawdza test przenośny. |
| Liturgia i jej źródło | Na telefonie zaliczono pobranie aktualnych czytań i pięciu pojedynczych części z niedzielnej strony. Dodatkowo sprawdzono brak dnia, złą domenę, puste dane, brak sekcji oraz wiele psalmów na kontrolnych danych. |
| Księgi | Zgodne wszystkie 73 kody, nazwy, kolejność i testamenty z C#. Wstęp Rodzaju otwarto przez interfejs; osobno pobrano rzeczywisty wspólny wstęp Jana oraz Rdz 50. Sprawdzono próg przejścia z Rdz 49, pierwsze siedem odsyłaczy i usuwanie przypisów. |
| Cytaty | Fizyczny iPhone pobrał cytat w każdej z pięciu kategorii; zaliczono przejście do tekstu i powrót do wyboru kategorii. Podczas wcześniejszej serii wystąpił rzeczywisty limit HTTP 429, dla którego dodano polski komunikat. |
| Wyszukiwarka | Zaliczono wpisanie „chleb”, wyszukanie klawiszem na klawiaturze, otwarcie drugiej strony, wykrycie linku powrotnego i brak wyników dla nieistniejącego słowa. Pusta fraza daje alert; po zamknięciu interfejs pozostaje dostępny. |
| Czytnik | Na sprzęcie VoiceOver po załadowaniu przeczytał datę z początku liturgii, a powrót otworzył ponownie formularz. Wyszukanie wersetu z listy przenosi do tekstu. Selekcja i kopiowanie są natywne; nie odczytywano prywatnego schowka i nie testowano zewnętrznej klawiatury. |
| TXT | Zaliczono otwarcie okna zapisu na urządzeniu i osobno rzeczywisty zapis UTF-8 z polskimi znakami oraz błąd przy niepoprawnym miejscu zapisu. Nie zapisano testowego dokumentu w prywatnym iCloud właściciela. |
| Ustawienia | Test na telefonie ustawił największy rozmiar, zamknął aplikację, uruchomił ją od nowa i odczytał tę samą wartość. Podgląd i czytnik używają tego samego skalowania. |
| Dystrybucja | Przygotowano lokalne archiwum i IPA. Dokładny podpis, suma pliku i wyniki końcowej kompilacji są w raporcie. Nie wysyłano do Apple ani na GitHub. |

## Porównanie z Windows 1.1.4–1.1.5.2 (29 listopada 2026)

Porównano pełny przyrost od `acf8194` do `5b32473`: kod C#, dokumentację i skrypt kompilacji, nie tylko notatki do wydań. Siedem zmian: 29d5818, 0b1b282, afa17e9, 7f3d58b, 544b5d5, d33a8d4 i 5b32473. Android nie jest podstawą tego porównania.

| Zmiana lub zachowanie w Windows | Odpowiednik i decyzja na iOS | Weryfikacja |
|---|---|---|
| Pola z podpisami, przyciski akcji, tekst wyniku i stan poniżej; kolejność przechodzenia klawiaturą | Natywne karty, opisane regulacje bez menu, oddzielny czytnik i powrót, komunikat pobierania lub błędu. Enter w wyszukiwarce odpowiada „Szukaj”. Nie przenosimy windowsowych skrótów z Alt. | Porównanie źródeł i wcześniejsze próby nawigacji opisane powyżej. Nowe przyciski sprawdzone z VO i na zrzutach. |
| Osobne wylosowanie, ponowne losowanie, zapis po wyniku i powrót do kategorii | Już obecne. Przed pierwszym wynikiem nie ma martwego przycisku zapisu. Bez zmiany algorytmu, kategorii, danych i zachowania po powrocie; zgodnie z potwierdzeniem autora. | Porównanie obsługi cytatu z obiema wersjami; wcześniejsza próba pięciu kategorii, niepowtarzana w tej serii. |
| Bezpośrednie słuchanie z kart liturgii i rozdziału; pauza, wznowienie, stop i zakończenie przy zmianie widoku | Przycisk „Posłuchaj” bezpośrednio pod „Czytaj”. Pobiera wybrany fragment lub używa już pobranego, uruchamia istniejący czytnik. „Czytaj” pozostaje ciche. Spóźniony wynik nie uruchamia innego rozdziału ani nie włącza głosu po zmianie karty. | iPhone: obie karty, rzeczywisty odczyt roli i podwójne stuknięcie VO, pauza/wznowienie/stop, powrót, zmiana części liturgii. Test opóźnionej odpowiedzi obejmuje zmianę wyboru i karty. |
| Czytanie numerów wersetów, domyślnie włączone | Przełącznik natywny; dotyczy wyłącznie mowy z numerowanego rozdziału, przy obu rodzajach syntezy. Rozróżnia oznaczenie wersetu od liczby należącej do tekstu. Oryginał pozostaje w czytniku, na liście wersetów i w TXT, również dla nowych zakładek Eleven Labs. | iPhone: numeracja, rzeczywiste liczby w zdaniu, znaczniki i pozycje, zgodność starszego zapisu, niezmieniona liturgia; przełączenie przez VO i ponowne uruchomienie aplikacji. |
| Oczyszczanie tekstu do syntezy z adresów, znaczników i ozdobników | Wspólne przygotowanie mowy lokalnej i Eleven Labs bez modyfikowania źródła ani eksportu. | Próby czyszczenia z adresem, punktorem i liczbą w treści. |
| Ustawienia silnika i głosu; pamięć osobno dla silnika, domyślne wartości, brak wybranego głosu, próbka | Pamięć głosów dla poszczególnych lokalnych dostawców, oddzielny katalog konta Eleven Labs. Polskie głosy lokalne; w chmurze każdy dostępny głos. Zachowana obsługa braku głosu, zmiany katalogu i ustawień starej instalacji. | Test preferencji, resetu, wartości brzegowych i aktualizacji panelu. |
| Regulacja tempa i głośności | iOS zachowuje przyjęty zakres 0–100 co 5, domyślnie 50 i 100, także lokalne sterowanie odtwarzaniem Eleven Labs. Nie zastępujemy go skalą Windows ani regulacją VoiceOver. | Testy przejścia od zapisanej wartości do wypowiedzi; UI ustawień na 17 Pro i małym ekranie. |
| Klucz, weryfikacja i usunięcie, katalog z paginacją, próbka, polska synteza Eleven Labs; pobieranie strumieniowe, bufor i błędy | Już obecne: pęk kluczy zamiast DPAPI, AVFoundation zamiast lokalnego serwera i odtwarzacza Windows; zachowano model, wybór głosu, dzielenie na części, wstępne pobranie i możliwość wznowienia. iOS dodatkowo obsługuje ekran blokady i sesję po restarcie. | Porównanie implementacji oraz wcześniejsze próby R-022–030. W tej serii zgodność zapisu i tekstu bez nowej płatnej syntezy. |
| Core Voice, SAPI 5 i poprawka SAPI 4 przez DirectSS w 32 bitach; skrypt i wersjonowanie wydań | Wyłącznie Windows. Na iOS odpowiednikiem są dostawcy głosów dostępni przez system Apple, nie składniki Windows. Wersja 1.0, build tylko ręcznie. | Porównanie kodu i konfiguracji obu platform. |
| Kalendarz, pobieranie ksiąg, wyszukiwanie, stronicowanie, źródła oraz format plików | Bez nowych zmian danych do przeniesienia z tego zakresu. Pozostają święta z Windows 1.1.3 i dotychczasowy eksport UTF-8 do Plików. | Porównanie różnic; regresja parserów i zapisu na telefonie. |

## Wyszukiwarka i Windows 1.1.5.3 (1 grudnia 2026)

Windows: trzy nowe zmiany po 5b32473, do 2f450d8. Odnośniki do wydań w README, trwały identyfikator trybu SAPI 4 zamiast indeksu i aktualizacja numeru Windows. Na iOS głos już jest zapamiętywany według identyfikatora; nie przenosimy DirectSS ani numeracji Windows.

Na prośbę użytkowników osobno sprawdzono Android 0.1 (4a7294c). W tej gałęzi są README.md i instalator, bez projektu źródłowego. W zasobach APK wiersz wyniku ma tytuł, fragment i przyciski „Czytaj cały rozdział” oraz „Posłuchaj całego rozdziału”. Obie akcje pobierają rozdział według kodu księgi i numeru. Android odtwarza go przy liście; iOS celowo otwiera do tego istniejący czytnik z pauzą, wznowieniem i zatrzymaniem, tak jak w kartach Liturgia i Czytaj Biblię. Nie dołączano kodu ani pakietu Android do portu.

| Funkcja | Odpowiednik iOS | Weryfikacja |
|---|---|---|
| Dwie akcje przy każdym trafieniu | Osobne, pełne nazwy pod fragmentem, kontekst księgi i pozycji w VoiceOver. Nieprawidłowy odnośnik nie psuje innych wyników ani eksportu. | Dane kontrolne: odnośniki względne, absolutne, nieprawidłowe, powtórzone; rzeczywiste trafienia „judasz”. |
| Właściwy rozdział i powrót | Wspólny czytnik i lektor; strona listy i miejsce zostają po cofnięciu. Pamięć pobranych rozdziałów w obrębie strony. Przy wspólnym adresie Rdz 49/50 dopasowanie według treści trafienia. | Test parsera i próba dwóch akcji z VoiceOver na iPhonie. |
| Fragmenty i zapis strony | Fragmenty są na liście trafień, bez dodatkowego zbiorczego czytnika. Formularz udostępnia zmianę strony oraz „Zapisz do pliku tekstowego” dla całej bieżącej strony. | testWyszukiwanie; testJudaszDwieAkcjeIPowrot. |

## Codzienne przypomnienie o liturgii

Pomysł Grzegorza dla urządzeń mobilnych. Sprawdzony Windows: 2f450d8, bez nowych zmian od poprzedniego porównania. Na iOS nie potrzeba serwera push ani zmiany w App Store Connect.

| Funkcja | Odpowiednik iOS | Weryfikacja |
|---|---|---|
| Codziennie o wybranej porze | Ustawienia → Przypomnienie o liturgii; zgoda dopiero po włączeniu, lokalna godzina i minuta. Jeden wpis w systemie również po zmianie godziny. | Testy harmonogramu na iPhonie: północ, ostatnia minuta, niepoprawne wartości, zastąpienie i anulowanie. Odmowa i działająca karta Liturgia na symulatorze SE. |
| Otwarcie czytań | Pełna liturgia dla lokalnej daty otwarcia. Ostatni zapis musi być kompletny i z tej samej daty. W razie braku pobranie z normalnego źródła lub przycisk ponowienia. | Testy braku zapisu, innej daty, fragmentu i uszkodzonych danych; odbiór powiadomienia z VoiceOver w raporcie R-036. |
| Obsługa bez wzroku i przy dużych literach | Regulacje „Godzina” i „Minuta”; przy dużym tekście osobne suwaki i przełącznik pod etykietą. W czytniku nagłówek z datą przed przyciskiem „Posłuchaj”. | Zrzuty urządzenia i małego symulatora, audyt kontrastu, wielkości i obcinania tekstu. |

## Windows 1.1.6 → iOS (17 grudnia 2026)

Sprawdzono siedem commitów od `2f450d8` do `439fe2c8985cd2abb38c4a8db41ca16f1e057771` (DostepnaBiblia.cs i Dokumentacja.txt). Nowsze zachowanie zastępuje odpowiednie wiersze historyczne wyżej. Dla tego wydania iOS właściciel wybrał wersję 1.1 z pierwszą kompilacją 6. Nie kopiujemy nagłówka sieciowego Windows.

| Zmiana Windows | Odpowiednik iOS i stan | Wynik |
|---|---|---|
| d83df80, df49264, ef377f8 — cała księga lub list; fokus po zmianie księgi i po Enterze | Wdrożone. Domyślna „Całość” przed „Wstępem” i rozdziałami. Numer 0 jest używany tylko przy pobieraniu wstępu. Zmiana nie zabiera fokusu; aktywacja na suwaku księgi prosi o przejście do rozdziałów. | iPhone z VO: List Judy, dwukrotne stuknięcie, regulacja Całość → Wstęp → Rozdział 1, powrót. Obsługa Entera w kodzie; bez zewnętrznej klawiatury. |
| d83df80 — tekst, głos, wersety i zapis jednej księgi | Wdrożone. Pobieranie po kolei z postępem, anulowaniem i zachowaniem gotowych części bieżącej księgi do ponowienia. Źródła i numeracja w TXT; odczyt numerów według preferencji. | iPhone: Księga Rut z żywego źródła i rzeczywisty zapis do pliku tymczasowego, List Judy z wyborem wersetu i odczytem, Rdz 50. W testach kontrolowanych przerwanie, ponowienie, niekompletna lista, wspólny adres i wiersze wersetów. Limit 429 zależy od serwisu. |
| 7f732ea — wyłącznik wspólny dla obu kart | Także w czytniku. Na iPhonie 5–120 minut co 5 i bezpośrednio za suwakiem pole od 1 minuty. Przełącznik „Odliczanie”, „Ustaw od nowa”, „Zamknij”. Nazwa przycisku podaje koniec odliczania. | iPhone: VO 5 → 10 → 15 minut, jeden gest do pola, rola i stan przełącznika, wpisanie 7 minut, zmiana, rezygnacja ze zmiany i wyłączenie. Audyt formularza i zrzuty; symulator SE: jasny, ciemny, najwyższy rozmiar i zwiększony kontrast. |
| 24b0774, 65f139e — pauza zamiast zatrzymania, również w przygotowaniu | Wdrożone. Czas biegnie niezależnie od pauzy i tekstu. Po upływie nie uruchamiamy spóźnionego odtwarzania. | Dwie rzeczywiste minuty odliczane w osobnych próbach, a także kontrolowane wygaśnięcie podczas pauzy, pobierania i przygotowania mowy. Odtwarzacz sprawdzony z wcześniejszą próbką Eleven Labs bez żądania syntezy. |
| 65f139e — jeden lokalny zapis i odtworzenie wyboru | Wdrożone. „Wznów ostatnie czytanie” z tytułem w Liturgii. Głos iPhone’a: pozycja słowa lub początek części do 180 znaków; Eleven Labs: część i pozycja nagrania. Po restarcie użytkownik decyduje o starcie. Zatrzymanie lub koniec usuwa zapis. | iPhone: ponowne uruchomienie przy Liście Judy i psalmie z 29 listopada, właściwe karty i regulacje. Zapis pozycji słowa, naturalny koniec i zgodność starszych danych. Silniki Windows nie są instalowane w iOS. |
| 439fe2c — wydanie oraz dokumentacja | Odpowiedniki opisane w Instrukcja.md i Co-testowac.txt. Po przeniesieniu funkcji ustalono osobno numer iOS 1.1 (6). Archiwizacja nie zmienia licznika. | Szczegóły testów i ograniczenia: [raport](../docs/task-memory/windows-116-01a21e18-12a1-7263-8438-22872efcb118/FINAL_REPORT.md). |
| Księgi bez oddzielnego wstępu w spisie, rozdziały pod wspólnym adresem | Wspólne wstępy z Ezd, 1 Sm, 1 Krl i 1 Krn. Osobne rozdziały w 2 Sm 15–16, Jr 42–43 i Rdz 49–50. Rozpoznawanie numerów w Lm 1 i Rdz 50, także w tekście lektora. Strona spisu służy też do odczytu pierwszego rozdziału bieżącej księgi. | iPhone: wszystkie rozdziały i wstępy Ne, 2 Krl i 2 Krn z serwisu, regulacje VoiceOver i próby wznowienia na danych kontrolnych. SE: 73/73 spisy i pierwsze rozdziały z pobranych stron. [Raport](../docs/task-memory/minuty-ksiegi-01a21e18-12a1-7263-8438-22872efcb118/FINAL_REPORT.md). |

## Wybór sposobu lektury — iOS 1.1 (7)

W odpowiedzi na uwagi z testów iOS rozdzielono czytanie i słuchanie. Podgląd Windows `439fe2c` nie zmienił się. Szczegóły i ograniczenia: [raport](../docs/task-memory/czytaj-posluchaj-01a21e18-12a1-7263-8438-22872efcb118/FINAL_REPORT.md).

| Wejście | Działanie na iPhonie | Sprawdzenie |
|---|---|---|
| „Czytaj” w Liturgii i Biblii, „Czytaj cały rozdział” przy trafieniu | Treść bez paska lektora, również po przerwanym odsłuchu. Zapis, zmiana rozmiaru i spis wersetów bez zmian. | VoiceOver na iPhonie: data, Rdz 50 oraz Mt 10 bez dodatkowego gestu. Powrót do właściwego wyniku. |
| „Posłuchaj”, „Posłuchaj całego rozdziału”, powrót do zapisu | Odtwarzanie, pauza, wznowienie, od początku, stop i wyłącznik. Gdy czas upłynie podczas pobierania, start pozostaje ręczny. | Próby iPhone: psalm, księga, Mt 26, powrót po zmianie karty. Wygaśnięcie w trakcie pobierania na danych kontrolnych. |
| Przypomnienie, losowy cytat i ponowne otwarcie cytatu | Bez automatycznej mowy. „Posłuchaj” bezpośrednio przed treścią. Przypomnienie poprzedzone datą. | testPosluchajPrzyCytacie, testLosowanieIPowrot, testPrawdziwePrzypomnienieWracaZInnejKarty. |
