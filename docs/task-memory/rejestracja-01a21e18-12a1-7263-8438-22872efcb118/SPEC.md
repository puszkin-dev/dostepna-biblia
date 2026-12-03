# Rejestracja — rozszerzenie portu iOS

Źródło w całości: `ios/rejestracja.txt` (§1–17 i cel ostateczny). Kontynuacja portu iOS i wydania z czytaniem; nie ponawiamy zakończonych odbiorów. Dziedziczone rejestry: `../port-ios-01a21e18-12a1-7263-8438-22872efcb118/TASK_REQUIREMENTS.md` i `../czytanie-glos-01a21e18-12a1-7263-8438-22872efcb118/TASK_REQUIREMENTS.md`. Konto tylko dla tej aplikacji. Bez zmieniania umów, finansów, innych aplikacji, wysyłki, publikacji i zewnętrznych testów. Informować na bieżąco.

R-001 — Konto, granice zgody, gałąź ios i maczek.cmd (§1–3, 16).

R-002 — JWT ES256 tylko na Macu i odczyt właściwego zespołu (§3–4).

R-003 — Zweryfikować jawny identyfikator, nie dublować go ani nie włączać usług (§4).

R-004 — Sprawdzić SKU, utworzyć kartę przez obsługiwaną metodę, potwierdzić Apple App ID (§5).

R-005 — Kategorie, język, nazwa, dane formalne i prawa do treści (§6, 14).

R-006 — Polskie pola i limity oraz poprawne autorstwo obu wersji (§7–8).

R-007 — Przepływ danych i odpowiedzi App Privacy; bez niepotwierdzonej publikacji (§9).

R-008 — Znaleźć politykę lub przygotować polski projekt i udokumentować brak URL (§10).

R-009 — Przeanalizować ankietę wieku, zapisać wiarygodne odpowiedzi i odczytać (§11).

R-010 — Przygotować deklarację iPhone tylko według dowodów dostępności (§12).

R-011 — Przygotować TestFlight i informacje do recenzji bez dystrybucji ani zaproszeń (§13).

R-012 — Zweryfikować grafiki, szyfrowanie, możliwości i Xcode w obu konfiguracjach (§14–15).

R-013 — Ponowne odczyty, synchronizacja i raport wszystkich 23 pozycji (§16–17).

Doprecyzowania: R-004/R-006 — oba słowa małymi literami; R-011 — na polecenie właściciela kontakt do recenzji pozostaje pusty.

## Dopiski właściciela — strony i pozostałe pola

Zastąpiono poprzednie polecenie o pustym kontakcie: dane Grzegorza Przystupy w obu formularzach. Właściciel wskazał do Copyright aplikacji iOS Mieczysława Bąka i aktualny rok. Publiczny dostęp do źródła został wskazany przez właściciela; nie posiada informacji o retencji u operatora. Uzupełnić maksymalnie dużo pól samodzielnie, zrozumiale opisać korzystanie z usług, nie deklarować niepotwierdzonych faktów. Zgoda na WWW nie jest zgodą na wydanie w sklepie.

R-014 — Opublikować strony marketingu/wsparcia i polityki prywatności bez podkatalogu; obaj autorzy i pierwowzór na obu stronach.

R-015 — Powiązać działające publiczne strony z aplikacją i kartą, sprawdzić wygląd, dostępność, archiwum i telefon.

R-016 — Wypełnić potwierdzony kontakt w obu formularzach, prawa do programu i rzetelne instrukcje recenzji.

R-017 — Numer kompilacji zmienia wyłącznie jawne uruchomienie podbij_build.sh. Przywrócono 1.0 (10); Archive nie zwiększa licznika. Nazwa projektu Xcode, schematu, targetu aplikacji, produktu i nowych archiwów: „dostępna biblia”. Alias na biurku prowadzi do przemianowanego projektu. Dopisek zastępuje wcześniejszy automatyczny przyrost przy archiwizacji. Nie zmienia identyfikatora pakietu ani historii starych archiwów.

Aktualizacja R-017: numer początkowy pierwszego wydania to 1 (zastępuje 10); bez zmian w zasadzie ręcznego podbijania, nazwie i wersji 1.0.

R-018 — Korekta R-017: techniczne nazwy w Xcode, ścieżki .app/.ipa i nowe archiwa bez „ę” („dostepna biblia”). Pod ikoną oraz w sklepie nadal „dostępna biblia”. Bez zmiany numeru i identyfikatora.

## 28.11.2026 — ustawienia mowy po testach

Źródło: oba zgłoszenia z `ios/babcia.txt` oraz późniejsze polecenie właściciela dotyczące języka. R-019 — prześledzić skalę od regulacji do wypowiedzi, zapewnić krok 5 punktów, spójność i migrację starych ustawień. R-020 — zidentyfikować przyczynę pozornych duplikatów, rozróżnić silniki i ich warianty, zachować wybór po restarcie; po doprecyzowaniu widoczne i używane mają być wyłącznie głosy języka polskiego. R-021 — sprawdzić regulacje, komunikaty i wybór gestami rzeczywistego VoiceOver oraz udokumentować granice pomiaru.

## ElevenLabs — rozszerzenie odczytu iOS

Pełne źródło prywatne: `ios/elevenlabs.txt`. R-022: wybór silnika, bezpieczny klucz użytkownika, sprawdzenie bez generacji, głosy konta i polska próbka wybranego głosu. R-023: polski eleven_v4, strumieniowy MP3, oczyszczenie bez utraty treści i podział najwyżej po 10 000 znaków. R-024: odtwarzanie przy napływie danych, najwyżej jeden następny fragment, brak równoległych duplikatów, anulowanie, atomowy cache. R-025: zachowanie sesji, wznowienie z pozycją, rozłączne polskie błędy i brak automatycznych płatnych ponowień. R-026: odbiór na telefonie, VoiceOver i API odroczony na wyraźne polecenie do otrzymania klucza; przygotować przypadki, nie uruchamiać testów.

Aktualizacja odbioru R-022–026: właściciel przekazał klucz do prób, odwołał wstrzymanie i wymaga rzeczywistej generacji w ElevenLabs, nie zastępowania jej sztucznym dźwiękiem. Używać bardzo krótkich fraz ze względu na niewielki limit. Nie włączać pliku z kluczem do repozytorium ani artefaktów testowych.

R-027 — wszystkie głosy udostępnione przez konto ElevenLabs mają być możliwe do wybrania niezależnie od wskazanego lub niepodanego języka, także głosy dodane ręcznie. Ograniczenie tylko do polskich głosów R-020 nadal dotyczy lokalnej syntezy iOS. Język tekstu w ElevenLabs pozostaje pl.

R-028 — przy każdej zmianie silnika w panelu mowy zachować fokus na regulacji; pierwszy szybki flick w prawo ma odczytać opcję nowego silnika, a powrót w lewo ponownie silnik. Jedyny głos jest informacją, nie wygaszoną regulacją. Sprawdzić rzeczywistą mowę przy szybkiej parze gestów na iPhonie, w obie strony, oraz oddzielnie czas przeliczenia i ułożenia panelu.

R-029 — w wyborze silnika i widocznych komunikatach rozdzielić „Eleven Labs”; nazwa na regulacji: „Eleven Labs — naturalne głosy neuronowe”. Bez zmian języka syntezy, katalogu konta, numeru kompilacji i bez publikacji.

R-030 — na wyraźne polecenie skonfigurować przekazany klucz w prywatnym pęku kluczy tej jednej instalacji iPhone’a. Sprawdzić rzeczywisty katalog po restarcie, bez syntezy, zapisu klucza w repozytorium lub w paczce aplikacji.

R-031 — wszystkie wejścia do regulacji wielkości liter, tytuł jej ekranu i suwak nazywają się „Wielkość tekstu Biblii”. Sekcja syntezy pozostaje „Czytanie na głos”; nie zmieniać zapisanych preferencji.

R-032 — nie przełączać systemowej blokady orientacji iPhone’a na potrzeby testów; poziom zadawać narzędziem testowym, sprawdzać układ, a gdy to nie działa, używać symulatora. Na zgłoszenie właściciela przywrócić blokadę pionową, jeśli jest wyłączona.

R-033 — Przenieść na iOS zachowanie liturgii z PR nr 1 Zvonimira (Windows 1.1.3, main acf8194): trzy Msze 25 grudnia z nazwami przy wybranych częściach, usunięcie martwych wskazówek wigilijnych, Wielka Sobota z Wigilią lub wyjaśnieniem przy braku wpisu. Zachować opublikowane teksty w razie awarii dodatkowego źródła. Sprawdzić na rzeczywistym iPhonie, bez zmiany wersji, buildu i dystrybucji.

R-034 — Porównać aktualny main 5b32473 z iOS i przenieść bezpośrednie „Posłuchaj” Dacha na karty Liturgia i Czytaj Biblię. Jeden wybór pobiera albo wykorzystuje aktualny tekst i uruchamia ten sam czytnik i transport; „Czytaj” bez automatycznej mowy. Zachować ustawienia, krok 5%, numer buildu i zasady dystrybucji. Sprawdzić na iPhonie z VoiceOver.

Zakres R-034 obejmuje cały przyrost od Windows 1.1.3: układ i akcje kart, pamięć głosu dla silnika, ustawienia i reset, odczyt numerów wersetów, pomijanie adresów i ozdobników w mowie, błędy, obsługę Eleven Labs i różnice platformowe. Wzorzec: Windows, nie Android. Według autora losowanie na iOS już działa właściwie — nie zmieniać go na wzór technicznej poprawki Windows. Wygląd sprawdza wykonawca na rzeczywistych zrzutach, nie grupa testerów.

R-035 — Sprawdzić stan gałęzi i zawartość Androida. Na iOS przy każdym trafieniu wyszukiwania udostępnić dwie jawne akcje: „Czytaj cały rozdział” i „Posłuchaj całego rozdziału”. Zachować frazę, stronę i miejsce po powrocie, odczyt i eksport dotychczasowych wyników, dostępność oraz numer 1.0 (4). Sprawdzić różne rozdziały dla frazy „judasz”.

R-036 — Dobrowolne codzienne przypomnienie lokalne o liturgii. Domyślnie wyłączone, zgoda po włączeniu, dostępny wybór godziny i minuty w czasie lokalnym, zmiana bez duplikatów, anulowanie i obsługa odmowy. Stuknięcie otwiera całą liturgię dnia otwarcia, także przy zimnym starcie; fokus na dacie, mowa wyłącznie na żądanie. Czytania z lokalnego zapisu lub sieci, z możliwością ponowienia. Sprawdzić na iPhonie, bez usług push i zmiany numeru.

Dopisek do R-005, R-007 i R-009: opisać faktyczny czytnik internetowy i prawa beneficjenta (w tym Marrakesz), uaktualnić strony i stosowne pola Apple, rozdzielić podstawę lokalnego prawa od regulaminu źródeł oraz sprawdzić klasyfikacje oficjalnych wydań.

R-037 — Bezpłatne pobranie i funkcje, brak zakupów i subskrypcji w aplikacji, bez reklam teraz i w przyszłości. Cena zero we wszystkich cennikach, rzetelna informacja o zewnętrznym Eleven Labs i oznaczenie obsługi VoiceOver dla iPhone’a.

Dopisek R-035/R-007: usunąć zbiorczy czytnik wyników, zachować listę, per-wynikowe akcje, powrót, stronicowanie i eksport bieżącej strony. Zapewnić brak wznowienia starej zbiorczej sesji ElevenLabs. Wszystkie kontrolki eksportu iOS, także etykieta ikony czytnika: „Zapisz do pliku tekstowego”. Nie zmieniać deklaracji przypiętego buildu 6 na podstawie nowszego kodu.

R-007: zweryfikować model osobistego klucza BYOK na podstawie kodu, umowy podstawowej, zasad API, DPA, informacji o treningu, zasad Apple i faktycznych pól w portalu. Właściciel upoważnia do publikacji deklaracji oraz wysłania do App Review, wyłącznie po potwierdzeniu zgodności. Nie podmieniać ani nie przebudowywać buildu 7 i nie zmieniać grup.

Dopisek R-007: rozstrzygnąć zakres definicji partnera na podstawie samodzielnych żądań HTTP, modelu własnego konta i porównania z ElevenLabsTTS-iOS, Diktat i Audissey. Nie wysyłać maili. Opublikować uzasadnioną deklarację, zgłosić tylko 1.0 (7) i odczytać stan.
