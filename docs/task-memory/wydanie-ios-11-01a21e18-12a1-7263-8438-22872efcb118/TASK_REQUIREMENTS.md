# Rejestr wydania 1.1

| ID | Warunek | Status | Źródło | Dowód |
|---|---|---|---|---|
| R-001 | Zebrać różnice względem sklepowej wersji 1.0, potwierdzić właściwą kompilację i wyrównać licznik wersji na gałęzi ios. | gotowe | Właściciel, 19.12.2026 | Mac, Windows i GitHub: b96b587. Numer 8, ten sam kod aplikacji co w 47e648e. Pytest licznika 18/18 na Macu. |
| R-002 | Utworzyć lub uzupełnić wydanie 1.1 w App Store Connect. Wpisać po polsku „Co nowego”, sprawdzić opis, obrazy, dane do recenzji oraz automatyczne udostępnienie. | gotowe | Właściciel, 19.12.2026 | Wersja 1.1: zapisano i odczytano promocję, opis, „Co nowego”, instrukcję dla recenzenta oraz komplet kontaktu. AFTER_APPROVAL. Zrzuty gotowe. |
| R-003 | Obsłużyć wydanie zdalnie przez API na Macu. Użyć właściwej kompilacji dopuszczonej do sklepu, przesyłając plik tylko jeśli brakuje go u Apple. | gotowe | Właściciel, 19.12.2026 | Odczyt API: 1.1 (8) VALID, APP_STORE_ELIGIBLE; data po poprawkach, zgodne „Co testować”, przypięcie potwierdzone. Bez ponownej wysyłki IPA. |
| R-004 | Przekazać aktualizację do App Review, potwierdzić stan po wysyłce i spójność repozytorium. Odróżnić wysyłkę od zatwierdzenia przez Apple. | gotowe | Właściciel, 19.12.2026 | Jedna wersja: iOS 1.1 (8). Zgłoszenie i wersja po wysyłce: WAITING_FOR_REVIEW. Dostarczenie do recenzji 19.12.2026 o 16:41:37 czasu polskiego nie oznacza zatwierdzenia. Kod produkcyjny bez zmian. |
| R-005 | Sprawdzić wszystkie zrzuty przed wysyłką. Wykluczyć banery, prywatne wiadomości i dane konta z publikowanych materiałów. | gotowe | Właściciel, 19.12.2026 | 14/14 oryginałów bez banerów, wszystkie obejrzane. Na serwerze Apple stan COMPLETE, zgodna kolejność i sumy plików. Materiały publicznej wersji 1.0 nienaruszone. |
