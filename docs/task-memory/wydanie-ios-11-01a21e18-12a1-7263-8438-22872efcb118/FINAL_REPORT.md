# Wydanie 1.1 dla iPhone’a

19.12.2026 o 16:41:37 czasu polskiego Apple przyjęło do kolejki App Review aktualizację „dostępna biblia” 1.1 (8). Odczyt po zapisie: WAITING_FOR_REVIEW dla zgłoszenia i wersji sklepowej. Wybrano udostępnienie po akceptacji (AFTER_APPROVAL), bez wyznaczonej daty. Nie jest to jeszcze potwierdzenie publikacji.

## Zakres i karta sklepu

Względem 1.0 (7) uwzględniono wybór całej księgi i wstępu, zapis do pliku, lektora, wyłącznik czasowy z własną liczbą minut, wznowienie lektury po zamknięciu, rozdzielenie czytania i słuchania, kolejność VoiceOver oraz poprawki ksiąg, rozdziałów i numeracji wersetów. Podstawą były zmiany 399dcf9..47e648e oraz instrukcja i mapa funkcji. [Teksty opublikowane w zgłoszeniu](../../../screenshots/1.1/Metadane-pl.json) i [materiały](../../../screenshots/Publikacja.md). API potwierdziło opis, promocję, polskie pole „Co nowego”, publiczne adresy, instrukcję dla recenzenta oraz kompletność kontaktu bez obowiązku logowania. Strony pomocy i prywatności odpowiedziały przez HTTPS.

Przy weryfikacji konta Apple: tylko Polska i Wielka Brytania, bez automatycznego dodawania krajów. Odczytano zerowe ceny w cenniku ręcznym i automatycznym. Opublikowane cechy iPhone’a: VoiceOver, większy tekst, ciemny wygląd, odpowiedni kontrast i rozróżnianie bez samego koloru. Nie zmieniano tych ustawień, deklaracji praw i prywatności ani grup TestFlight.

## Kompilacja i dostęp zdalny

Użyto już przesłanej 17.12.2026 o 19:17:46 kompilacji, po ostatnich zmianach aplikacji i podniesieniu numeru na Macu. Wersja, data, numer, identyfikator, „Co testować” oraz stan w API są zgodne. To weryfikacja przez metadane, nie porównanie bajtów paczki z serwera. Numer 8 z Maca uzgodniony na ios w b96b587, bez kolejnej rezerwacji. Podgląd origin/main 439fe2c8985cd2abb38c4a8db41ca16f1e057771 bez nowych zmian. Nie zmieniano kodu aplikacji.

Połączenie przez maczek.cmd. App Store Connect API: zapis metadanych, przesłanie zrzutów, powiązanie kompilacji i wysyłka do recenzji. Transporter 4.3.1: zdalne uwierzytelnienie kluczem API w trybie odczytu dostawcy zwróciło właściwy zespół. Nie przesyłano ponownie pliku IPA i nie testowano przesyłania nowego archiwum. Do kolejnych wydań najpierw sprawdzić dostępną wersję i numer w Apple. Jeśli nowej kompilacji brakuje, po zleceniu wysyłki wykonać archiwum, eksport dystrybucyjny i transfer z Maca. Nie zapisywać klucza ani tokenu w repozytorium.

## Kontrola na urządzeniach

Xcode 27.3. Na Macu 18/18 prób licznika i 27/27 pełnego zestawu pytest z symulatorem. Windows: 11 zaliczonych, 16 zależnych od środowiska pominiętych. Fizyczny iPhone 17 Pro: test przejścia przez ekrany i zrzutów, a po teście lokalnie podpisana aplikacja Release 1.1 (8) zainstalowana i uruchomiona. Potwierdzono proces, numer, zespół, identyfikator i brak szyfrowania wymagającego dokumentacji. Nie jest to instalacja z App Store. Próby VoiceOver dla niezmienionego kodu czytnika opisano [w poprzednim raporcie](../czytaj-posluchaj-01a21e18-12a1-7263-8438-22872efcb118/FINAL_REPORT.md); podczas przygotowania materiałów nie powtarzano całego audytu.

Sklep11TelefonC i Sklep11Max: siedem kadrów w ciemnym motywie z iPhone’a oraz siedem jasnych z symulatora iPhone’a 17 Pro Max. Przegląd wizualny zrzutów przez asystenta, nie przez dodatkowego testera. Pierwszą serię z banerem odrzucono przed wysyłką i usunięto jej obrazy z wyników roboczych. Poprawiono jedynie próbę Xcode: oczekiwanie na zniknięcie powiadomienia, kadr aplikacji, lokalny głos na czas próby i ponowienie niedokładnego ruchu automatu. Zrzuty wyłącznika nie zmieniają odliczania. Pliki 1206 × 2622 i 1320 × 2868 bez przezroczystości. Porównano sumy obu lokalnych kopii i obrazy przetworzone przez Apple.

Dokumentacja Apple: [nowa wersja](https://developer.apple.com/help/app-store-connect/update-your-app/create-a-new-version/), [pola karty](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/), [przesyłanie materiałów](https://developer.apple.com/documentation/appstoreconnectapi/uploading-assets-to-app-store-connect).

| ID | Status | Wynik i dowód |
|---|---|---|
| R-001 | gotowe | Mac, Windows i GitHub: b96b587. Numer 8, ten sam kod aplikacji co w 47e648e. Pytest licznika 18/18 na Macu. |
| R-002 | gotowe | Wersja 1.1: zapisano i odczytano promocję, opis, „Co nowego”, instrukcję dla recenzenta oraz komplet kontaktu. AFTER_APPROVAL. Zrzuty gotowe. |
| R-003 | gotowe | Odczyt API: 1.1 (8) VALID, APP_STORE_ELIGIBLE; data po poprawkach, zgodne „Co testować”, przypięcie potwierdzone. Bez ponownej wysyłki IPA. |
| R-004 | gotowe | Jedna wersja: iOS 1.1 (8). Zgłoszenie i wersja po wysyłce: WAITING_FOR_REVIEW. Dostarczenie do recenzji 19.12.2026 o 16:41:37 czasu polskiego nie oznacza zatwierdzenia. Kod produkcyjny bez zmian. |
| R-005 | gotowe | 14/14 oryginałów bez banerów, wszystkie obejrzane. Na serwerze Apple stan COMPLETE, zgodna kolejność i sumy plików. Materiały publicznej wersji 1.0 nienaruszone. |
