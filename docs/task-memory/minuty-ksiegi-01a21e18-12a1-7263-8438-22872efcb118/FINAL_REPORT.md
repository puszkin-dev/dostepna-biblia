# Wyłącznik i dostęp do ksiąg na iOS

**Wyłącznik.** W Liturgii, w karcie Czytaj Biblię i przy lektorze jedna regulacja. Po niej od razu pole „Wpisz własną liczbę minut”, potem „Odliczanie”. Suwak zaczyna od 5 i kończy na 120. W polu dokładna dodatnia liczba całkowita. Ponowne użycie suwaka czyści wpis. Zmiana już trwającego odliczania wymaga „Ustaw od nowa”.

Na iPhonie 17 Pro XCTest z rzeczywistą usługą VoiceOver odczytał: „Wstrzymaj odtwarzanie po 5 minut regulacja”, „10 minut”, „15 minut”, „Wpisz własną liczbę minut Pole tekstowe”, „Odliczanie Przełącznik wyłączone”, „włączone”. Wpisanie 1 i 7 testowano przez klawiaturę automatyzacją bez VO. Próba z Listem Judy: wykrycie przycisku wznowienia po 63,33 s od włączenia; to nie pomiar ostatniej próbki dźwięku. Po restarcie powrót na żądanie.

Na zrzutach z symulatora SE w jasnym motywie ramka była za blada, wzmocniono ją kolorem ścieżki suwaka. Sprawdzono też ciemny motyw i największy tekst z kontrastem: pełny podpis nad polem, przewijanie, przełącznik pod podpisem. Analiza zrzutów, nie opinia człowieka.

Kontrola ksiąg trwa.

| ID | Status | Wynik i dowód lub przyczyna braku |
|---|---|---|
| R-001 | gotowe | Czas5a: gesty na telefonie, minimum 5, krok 5, jeden flick. Test natywny wszystkich 24 wartości i obu granic. |
| R-002 | gotowe | Czas5a/b na iPhonie: 7 i zmiana na 120, włączenie na minutę, pauza i powrót po restarcie. Liczby ujemne, zero, ułamki, zbyt duże wartości odrzucane. Zrzuty Czas5jasny2 i Czas5duzy2 na SE. |
| R-003 | w_toku | Ne, 2-Krl i 2-Krn bez odnośnika 0. Zmiana walidacji w przygotowaniu. |
| R-004 | w_toku | W 2-Sm pod adresem 15 jest też 16. W Jer lista pomija 43. Serwis zwrócił 429, próby wznowione po Retry-After. |
| R-005 | w_toku | Wyłącznik sprawdzony z VoiceOver, audytami i na zrzutach. Windows 10 zaliczonych, 15 tylko macOS. Mac 25 zaliczonych. Do sprawdzenia księgi i wynikowe wydanie. |
