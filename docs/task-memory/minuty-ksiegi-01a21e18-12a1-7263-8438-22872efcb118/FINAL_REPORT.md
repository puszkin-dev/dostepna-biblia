# Wyłącznik i dostęp do ksiąg na iOS

**Wyłącznik.** W Liturgii, w karcie Czytaj Biblię i przy lektorze jedna regulacja. Po niej od razu pole „Wpisz własną liczbę minut”, potem „Odliczanie”. Suwak zaczyna od 5 i kończy na 120. W polu dokładna dodatnia liczba całkowita. Ponowne użycie suwaka czyści wpis. Zmiana już trwającego odliczania wymaga „Ustaw od nowa”.

Na iPhonie 17 Pro XCTest z rzeczywistą usługą VoiceOver odczytał: „Wstrzymaj odtwarzanie po 5 minut regulacja”, „10 minut”, „15 minut”, „Wpisz własną liczbę minut Pole tekstowe”, „Odliczanie Przełącznik wyłączone”, „włączone”. Wpisanie 1 i 7 testowano przez klawiaturę automatyzacją bez VO. Próba z Listem Judy: wykrycie przycisku wznowienia po 63,33 s od włączenia; to nie pomiar ostatniej próbki dźwięku. Po restarcie powrót na żądanie.

Na zrzutach z symulatora SE w jasnym motywie ramka była za blada, wzmocniono ją kolorem ścieżki suwaka. Sprawdzono też ciemny motyw i największy tekst z kontrastem: pełny podpis nad polem, przewijanie, przełącznik pod podpisem. Analiza zrzutów, nie opinia człowieka.

**Księgi.** Przed zmianą walidacja odrzucała wszystko, co nie zaczynało się od zera lub nie miało ciągłej numeracji. Źródło nie prezentuje osobnego wstępu w spisach Nehemiasza, Drugiej Księgi Królewskiej, Drugiej Księgi Kronik i Drugiej Księgi Samuela. Na stronach Ezd, 1 Krl, 1 Krn i 1 Sm potwierdzono wspólne wprowadzenia. Aplikacja używa ich z właściwym tytułem i adresem źródłowym; akceptuje też spis zaczynający się od 1 bez wspólnego wstępu. Wspólna kontrola spisu działa podczas pobierania, składania tekstu i odtwarzania zapisu. Postęp bierze ostatni numer, nie liczbę pozycji pomniejszoną o jeden.

Źródło dołącza 2 Sm 16 do 15, a Jr 43 do 42. Teraz rozdziały można otworzyć osobno, połączyć w jedną lekturę i wskazać w wynikach wyszukiwania. Aplikacja rozpoznaje potwierdzone granice, nie zgaduje treści innych brakujących rozdziałów. Przy wczytywaniu spisu zachowuje jego stronę w pamięci na potrzeby pierwszego rozdziału bieżącej księgi. Poprawiono także przejście do wersetów sklejonych z nazwą litery w Lamentacjach i do ostatniego wersetu Rdz 50, gdzie źródło nie podało znacznika numeru.

**Próby z serwisem na iPhonie 17 Pro.** W Ksiega5koniec kod aplikacji pobrał wstęp oraz pierwszy i ostatni rozdział każdej ze zgłoszonych ksiąg. Nehemiasza wczytano również w całości z wszystkimi 13 rozdziałami. Ostatnie rozdziały Ne 13, 2 Krl 25 i 2 Krn 36 miały odpowiednio 31, 30 i 23 pozycje w spisie wersetów. Ksiega5duze: przez interfejs otwarto „Całość” Drugiej Królewskiej i Drugiej Kronik, potwierdzając wspólny wstęp oraz obecność kolejno wszystkich 25 i 36 nagłówków rozdziałów w czytniku. Ksiega5vo2 i po ujednoliceniu testu Ksiega5final: właściwy początek pierwszego rozdziału Nehemiasza i przycisk przejścia do wersetu.

W każdej z trzech ksiąg po dwukrotnym stuknięciu na wyborze księgi i dwóch przesunięciach w górę usługa VoiceOver zwróciła „Wybierz rozdział Całość regulacja”, „Wstęp”, „Rozdział 1”. W dwóch długich księgach gestami wrócono do „Całość”. Sam przycisk „Czytaj” uruchomiono automatycznie bez VoiceOver. Nie odsłuchiwano całych ksiąg. Wznowienie tych trzech sprawdzono na danych kontrolnych w ReadingsTests/testListaOdJedynkiCalyTekstIPowrot, nie odtwarzano kolejno wszystkich rozdziałów lektorem.

Po próbach sprawdzono podpis (9N975WV782, com.dostepna.biblia), nazwę „dostępna biblia”, wersję 1.1 (6), instalację i działanie procesu wydania Release na telefonie.

**Zakres i odtworzenie kontroli.** Na Windows pobrano z adresów używanych przez aplikację wykazy i pierwsze rozdziały 73 ksiąg. Po odpowiedzi 429 odczekiwano wskazany czas przed ponowieniem. Próba Ksiega5pelne na symulatorze SE odtwarzała rzeczywiste strony w kodzie iOS (nie symulowane akapity). Sprawdziła spis, wczytanie pierwszego rozdziału, zgodność z wymaganiami zapisu do wznowienia i obecność wersetów. Dodatkowo przeczytała wspólne wstępy czterech ksiąg i zweryfikowała podział stron Rdz 49, 2 Sm 15, Jr 42 oraz liczby wersetów po podziale. Nie oznacza to przejrzenia wszystkich rozdziałów z całej Biblii ani ręcznej próby VoiceOver dla każdej z 73 ksiąg. Ograniczenia liczby zapytań pozostają po stronie serwisu.

Do odtworzenia testu SourceTests/testPrzykladyKsiagZPamieciPodrecznej potrzebne są poza repozytorium strony HTML zapisane w Library/Caches/ProbyKsiag aplikacji jako KOD-NUMER.html: rozdział 1 każdej księgi (dla Ab, Flm, Jud, 2-J, 3-J strona 0), dodatkowo Ezd-0, 1-Sm-0, 1-Krl-0, 1-Krn-0, 2-Sm-15, Jer-42 i Rdz-49. Test nie wykonuje żądań. Przy braku folderu raportuje pominięcie. Próby pobrania pełnych długich ksiąg przez interfejs uruchamia się wyłącznie na żądanie z warunkiem kompilacji PELNY_AUDYT_KSIAG.

Testy biblioteki i interfejsu uruchomiono poleceniem xcodebuild test z wyborem metod. Na iPhonie 17 Pro, Ksiega5f: 54/54 testów natywnych bez błędów; Xcode nadal ostrzega o synchronicznej obsłudze sesji audio i priorytecie wątku przy dekodowaniu. Nie zamawiano syntezy w chmurze. python -m pytest -q ios/Sprawdzenia: na Windowsie 10 zaliczonych, 16 zależnych od macOS pominiętych; na Macu z BIBLIA_TEST_DESTINATION wskazującym SE wszystkie 26 zaliczone. Bez zmiany blokady obrotu, numeru kompilacji i bez publikacji u Apple. Kontrola origin/main: 439fe2c8985cd2abb38c4a8db41ca16f1e057771, brak zmian.

| ID | Status | Wynik i dowód lub przyczyna braku |
|---|---|---|
| R-001 | gotowe | Czas5a: gesty na telefonie, minimum 5, krok 5, jeden flick. Test natywny wszystkich 24 wartości i obu granic. |
| R-002 | gotowe | Czas5a/b na iPhonie: 7 i zmiana na 120, włączenie na minutę, pauza i powrót po restarcie. Liczby ujemne, zero, ułamki, zbyt duże wartości odrzucane. Zrzuty Czas5jasny2 i Czas5duzy2 na SE. |
| R-003 | gotowe | iPhone: Ksiega5koniec, Ksiega5duze, Ksiega5final. Wstępy oraz 13, 25 i 36 rozdziałów z serwisu. Rzeczywiste komunikaty VoiceOver przy wyborze. Ksiega5f: zapis, odczyt i odtworzenie wyboru trzech ksiąg na danych kontrolnych. |
| R-004 | gotowe | Ksiega5pelne: spis i pierwszy rozdział 73/73 z odpowiedzi serwisu na symulatorze SE. Dodatkowo rozdzielone strony 2 Sm, Jr i Rdz, wspólny wstęp 2 Sm oraz 22 wersety Lm 1. Szczegóły w raporcie. |
| R-005 | gotowe | iPhone 17 Pro: 54/54 w Ksiega5f, dodatkowe próby źródła i gestów. Podpis, instalacja i uruchomienie Release 1.1 (6). Instrukcja, mapa, Co-testowac.txt, wyniki i kod na ios. Bez publikacji u Apple. |

### Sprawdzone księgi

Wyniki próby Ksiega5pelne, kolejność katalogu iOS. Liczba pozycji obejmuje wstęp i rozdziały, bez dodatkowej opcji „Całość”. Ostatnia kolumna to liczba pozycji listy wersetów w pierwszym rozdziale, nie ocena kompletności przekładu.

| Księga | Pozycji w spisie | Wersety rozdziału 1 |
|---|---:|---:|
| Księga Rodzaju (Rdz) | 51 | 31 |
| Księga Wyjścia (Wj) | 41 | 22 |
| Księga Kapłańska (Kpl) | 28 | 17 |
| Księga Liczb (Lb) | 37 | 54 |
| Księga Powtórzonego Prawa (Pwt) | 35 | 46 |
| Księga Jozuego (Joz) | 25 | 18 |
| Księga Sędziów (Sdz) | 22 | 36 |
| Księga Rut (Rt) | 5 | 22 |
| 1 Księga Samuela (1-Sm) | 32 | 28 |
| 2 Księga Samuela (2-Sm) | 25 | 27 |
| 1 Księga Królewska (1-Krl) | 23 | 53 |
| 2 Księga Królewska (2-Krl) | 26 | 18 |
| 1 Księga Kronik (1-Krn) | 30 | 53 |
| 2 Księga Kronik (2-Krn) | 37 | 18 |
| Księga Ezdrasza (Ezd) | 11 | 11 |
| Księga Nehemiasza (Ne) | 14 | 11 |
| Księga Tobiasza (Tb) | 15 | 22 |
| Księga Judyty (Jdt) | 17 | 16 |
| Księga Estery (Est) | 11 | 22 |
| 1 Księga Machabejska (1-Mch) | 17 | 64 |
| 2 Księga Machabejska (2-Mch) | 16 | 36 |
| Księga Hioba (Hi) | 43 | 22 |
| Księga Psalmów (Ps) | 151 | 6 |
| Księga Przysłów (Prz) | 32 | 32 |
| Księga Koheleta (Eklezjastes) (Koh) | 13 | 18 |
| Księga Pieśni nad pieśniami (Pnp) | 9 | 18 |
| Księga Mądrości (Mdr) | 20 | 16 |
| Mądrość Syracha (Eklezjastyk) (Syr) | 52 | 27 |
| Księga Izajasza (Iz) | 67 | 31 |
| Księga Jeremiasza (Jer) | 53 | 19 |
| Lamentacje (Lm) | 6 | 22 |
| Księga Barucha (Ba) | 7 | 22 |
| Księga Ezechiela (Ez) | 49 | 28 |
| Księga Daniela (Dn) | 15 | 21 |
| Księga Ozeasza (Oz) | 15 | 9 |
| Księga Joela (Jl) | 5 | 20 |
| Księga Amosa (Am) | 10 | 15 |
| Księga Abdiasza (Ab) | 2 | 21 |
| Księga Jonasza (Jon) | 5 | 16 |
| Księga Micheasza (Mi) | 8 | 16 |
| Księga Nahuma (Na) | 4 | 7 |
| Księga Habakuka (Ha) | 4 | 17 |
| Księga Sofoniasza (So) | 4 | 18 |
| Księga Aggeusza (Ag) | 3 | 15 |
| Księga Zachariasza (Za) | 15 | 17 |
| Księga Malachiasza (Ml) | 4 | 14 |
| Ewangelia wg św. Mateusza (Mt) | 29 | 25 |
| Ewangelia wg św. Marka (Mk) | 17 | 45 |
| Ewangelia wg św. Łukasza (Lk) | 25 | 80 |
| Ewangelia wg św. Jana (J) | 22 | 51 |
| Dzieje Apostolskie (Dz) | 29 | 26 |
| List św. Pawła Ap. do Rzymian (Rz) | 17 | 32 |
| 1 List św. Pawła Ap. do Koryntian (1-Kor) | 17 | 31 |
| 2 List św. Pawła Ap. do Koryntian (2-Kor) | 14 | 24 |
| List św. Pawła Ap. do Galatów (Gal) | 7 | 24 |
| List św. Pawła Ap. do Efezjan (Ef) | 7 | 23 |
| List św. Pawła Ap. do Filipian (Flp) | 5 | 30 |
| List św. Pawła Ap. do Kolosan (Kol) | 5 | 29 |
| 1 List św. Pawła Ap. do Tesaloniczan (1-Tes) | 6 | 10 |
| 2 List św. Pawła Ap. do Tesaloniczan (2-Tes) | 4 | 12 |
| 1 List św. Pawła Ap. do Tymoteusza (1-Tym) | 7 | 20 |
| 2 List św. Pawła Ap. do Tymoteusza (2-Tym) | 5 | 18 |
| List św. Pawła Ap. do Tytusa (Tyt) | 4 | 16 |
| List św. Pawła Ap. do Filemona (Flm) | 2 | 25 |
| List do Hebrajczyków (Hbr) | 14 | 14 |
| List św. Jakuba Ap. (Jk) | 6 | 27 |
| 1 List św. Piotra Ap. (1P) | 6 | 25 |
| 2 List św. Piotra Ap. (2P) | 4 | 21 |
| 1 List św. Jana Ap. (1-J) | 6 | 10 |
| 2 List św. Jana Ap. (2-J) | 2 | 13 |
| 3 List św. Jana Ap. (3-J) | 2 | 15 |
| List Judy (Jud) | 2 | 25 |
| Apokalipsa św. Jana (Ap) | 23 | 20 |
