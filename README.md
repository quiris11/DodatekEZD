# DodatekEZD – alternatywa dla EZD AddIn dla Linuksa i macOS

**DodatekEZD** to funkcjonalny odpowiednik aplikacji **EZD AddIn** dla systemów Linux i macOS. Aplikacja integruje się z systemem EZD i obsługuje linki `ezd://`.

## Co potrafi DodatekEZD?

DodatekEZD realizuje te same główne zadania co EZD AddIn:

- **Bezpośrednie edytowanie dokumentów w EZD** – otwieranie dokumentów z EZD, edycja w programie biurowym i zapis z powrotem do EZD bez konieczności ręcznego pobierania i wgrywania.
- **Porównywanie zmian w plikach** - możliwość porównywania zmian w różnych formatach plików (TXT, RTF, ODT, DOC, DOCX), jak również zmiany w arkuszach kalkulacyjnych (CSV, ODS, XLS, XLSX).
- **Elektroniczne podpisywanie dokumentów** – integracja z lokalnie zainstalowanym serwerem podpisu [DSS WebApp](https://ec.europa.eu/digital-building-blocks/DSS/webapp-demo/) umożliwiającym składanie podpisu elektronicznego na dokumentach obsługiwanych przez EZD. DodatekEZD przy każdym uruchomieniu automatycznie sprawdza, czy serwer DSS WebApp działa i w razie potrzeby uruchamia go samodzielnie.

> **Ograniczenie:** Z uwagi na ograniczenia samego DSS WebApp, nie są obsługiwane **wielokrotne** podpisy XAdES w trybie *detached* (zewnętrzny) oraz XAdES w trybie *enveloping* (otaczający).

## Czego DodatekEZD nie robi?

Nie zaimplementowano funkcji:

- **wydruku kodów EPL (RPW/składu)**

---

## Struktura repozytorium

Skrypty instalacyjne wymagają następującej struktury katalogów – należy pobrać całe repozytorium, a nie tylko pojedynczy skrypt:

```tree
DodatekEZD/
├── app/
├── dss/
│   └── Dockerfile
├── install/
│   ├── icon/
│   ├── setup_linux.sh
│   └── setup_macos.sh
└── uninstall/
    ├── uninstall_linux.sh
    └── uninstall_macos.sh
```

---

## Wymagania wstępne

### Linux

- dystrybucja z `apt` (Debian/Ubuntu) **albo** `dnf` (Fedora/RHEL)
- dostęp do `sudo` (instalacja pakietów)
- dostęp do internetu (pobierany jest pakiet DSS ~400 MB)

### macOS

- zainstalowany [Homebrew](https://brew.sh)
- dostęp do internetu (pobierany jest pakiet DSS ~400 MB)

---

## Instalacja

### Linux

```bash
chmod +x setup_linux.sh
./setup_linux.sh
```

Skrypt wykona kolejno:

1. Instalację wymaganych pakietów (Python, biblioteki GUI, Podman) przez `apt` lub `dnf`.
2. Skopiowanie plików aplikacji do katalogu użytkownika.
3. Utworzenie wirtualnego środowiska Pythona, instalację zależności (`install/requirements.txt`) i sprawdzenie, czy niczego nie brakuje.
4. Rejestrację obsługi linków `ezd://` w środowisku graficznym (plik `.desktop`).
5. Pobranie pakietu DSS do `~/Downloads/`.
6. Zbudowanie obrazu kontenera DSS w Podman.
7. Uruchomienie kontenera DSS nasłuchującego na `http://localhost:8080`.

### macOS

```bash
chmod +x setup_macos.sh
./setup_macos.sh
```

Skrypt wykona kolejno:

1. Instalację zależności przez Homebrew (`python@3.15`, `python-tk@3.15`, `podman`).
2. Skopiowanie plików aplikacji do katalogu użytkownika.
3. Utworzenie wirtualnego środowiska Pythona, instalację zależności (`install/requirements.txt`) i sprawdzenie, czy niczego nie brakuje.
4. Skompilowanie aplikacji `DodatekEZD.app` i zarejestrowanie jej jako obsługi linków `ezd://`.
5. Pobranie pakietu DSS do `~/Downloads/`.
6. Zbudowanie obrazu kontenera DSS w Podman.
7. Uruchomienie kontenera DSS nasłuchującego na `http://localhost:8080`.

Wersja Pythona jest ustalona w skrypcie (`PYTHON_VERSION`). Instalator instaluje ją przez Homebrew wprost, więc nie zostanie usunięta przy porządkach Homebrew (`brew autoremove`) ani nie zmieni się, gdy domyślny `python3` przejdzie na nowszą wersję.

### Odbudowa samego środowiska Pythona

Środowisko Pythona dodatku jest odizolowane od pakietów systemowych i Homebrew. Gdyby mimo to przestało działać (np. po aktualizacji systemu), można je odbudować bez ponownej instalacji DSS i bez zmian w plikach aplikacji:

```bash
./setup_macos.sh --python-only    # macOS
./setup_linux.sh --python-only    # Linux
```

Po wykonaniu odpowiedniego skryptu DodatekEZD jest gotowy do użycia.

---

## Ścieżki instalacji

| Zasób | Linux | macOS |
|-------|-------|-------|
| Pliki aplikacji | `~/.local/share/DodatekEZD/` | `~/Library/Application Support/DodatekEZD/` |
| Wirtualne środowisko Pythona | `~/.DodatekEzdVenv/` | `~/.DodatekEzdVenv/` |
| Serwer DSS | `~/.local/share/DssWebApp/` | `~/Library/Application Support/DssWebApp/` |
| Dane robocze (pobrane pliki) | `~/.DodatekEzdData/` | `~/.DodatekEzdData/` |
| Logi | `~/.cache/DodatekEzd.log` | `~/Library/Logs/DodatekEzd.log` |
| Cache ZIP DSS | `~/Downloads/dss-demo-bundle-6.3.zip` | `~/Downloads/dss-demo-bundle-6.3.zip` |

---

## Deinstalacja

### Linux

```bash
chmod +x uninstall/uninstall_linux.sh
./uninstall/uninstall_linux.sh
```

### macOS

```bash
chmod +x uninstall/uninstall_macos.sh
./uninstall/uninstall_macos.sh
```

---

## Konfiguracja innych podpisów elektronicznych

Plik `smart_card_config.toml` (w katalogu „Pliki aplikacji") zawiera gotową konfigurację dla:

- **Sigillum Karta Blue**
- **e-Dowód – Podpis Osobisty**

Aby dodać inny rodzaj podpisu, należy uzupełnić plik o:

- ścieżkę do biblioteki PKCS#11 (plik `.so` na Linuksie, `.dylib` na macOS),
- etykietę slotu tokenu (label) – **bez numeru slotu**, ponieważ numery mogą się zmieniać między sesjami.

Listę dostępnych tokenów i ich etykiet wyświetlisz poleceniem:

```bash
pkcs11-tool --module /ścieżka/do/biblioteki.so --list-token-slots
```

## Adres serwera DSS

W pliku `smart_card_config.toml` znajduje się również wpis:

```toml
base_url = "http://localhost:8080/services/rest"
```

Domyślnie DodatekEZD korzysta z serwera [DSS WebApp](https://ec.europa.eu/digital-building-blocks/DSS/webapp-demo/) zainstalowanego lokalnie na komputerze użytkownika. Można tu jednak podać adres serwera DSS działającego w sieci lokalnej – wówczas instalacja kontenera DSS na komputerze użytkownika nie jest konieczna.

## Własna konfiguracja znacznika czasu (TSP)

DSS WebApp domyślnie korzysta z wbudowanego, niekwalifikowanego źródła znacznika czasu. Jeśli korzystasz z innego serwera TSP (ang. *Time Stamp Protocol*), możesz podmienić tę konfigurację na dwa sposoby.

### Automatyczna konfiguracja podczas instalacji

Jeśli przed uruchomieniem instalatora umieścisz plik `tsp-config.xml` w folderze `~/Downloads`, zostanie on automatycznie skopiowany do obrazu kontenera. Nie są potrzebne żadne dodatkowe kroki.

Instalator nie gubi zapisanej konfiguracji TSP:

- plik z `~/Downloads` ma pierwszeństwo; jeśli różni się od zainstalowanego, poprzedni zostaje zachowany jako `tsp-config.backup-<data>.xml` w katalogu serwera DSS,
- gdy w `~/Downloads` nie ma pliku, ponowna instalacja zostawia dotychczasową konfigurację,
- deinstalator przed usunięciem katalogu DSS zapisuje konfigurację do `~/Downloads/tsp-config.xml`, skąd zabierze ją kolejna instalacja (jeśli w `~/Downloads` jest już inny plik o tej nazwie, nie zostanie nadpisany – konfiguracja trafi do `tsp-config.backup-<data>.xml`).

### Ręczna konfiguracja w działającym kontenerze

Jeśli chcesz zmienić konfigurację TSP po instalacji, możesz edytować plik bezpośrednio w kontenerze:

```bash
podman exec -it dss bash
nano /opt/dss-demo-bundle-6.3/apache-tomcat-11.0.9/webapps/ROOT/WEB-INF/classes/config/tsp-config.xml
```

Zakomentuj lub usuń istniejącą zawartość i wstaw własną konfigurację wskazującą na wybrany serwer TSP. Po zapisaniu zmian zrestartuj kontener:

```bash
podman restart dss
```

> **Uwaga:** Zmiany wprowadzone bezpośrednio w kontenerze nie są trwałe — zostaną utracone po jego usunięciu i ponownym uruchomieniu (`podman rm`). Aby utrwalić konfigurację, umieść `tsp-config.xml` w `~/Downloads` i uruchom instalator ponownie (pełna instalacja, bez `--python-only`).
