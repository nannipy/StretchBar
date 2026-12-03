# StretchBar

Una piccola app nativa per nascondere le icone nella barra menu del Mac. Funziona da macOS 13 su Apple Silicon e Intel.

## Uso

1. Se Hidden Bar è in esecuzione, chiudila prima della prova per evitare che le due app agiscano sulla stessa barra.
2. Apri **StretchBar.app** e cerca la freccia nella barra dei menu.
3. Tenendo premuto **⌘**, trascina a sinistra della freccia le icone che vuoi nascondere. Le icone a destra rimangono visibili.
4. Avvicina il puntatore al bordo superiore per mostrare le icone. Puoi anche fare clic su **>** per mostrarle o su **<** per nasconderle. Il clic destro apre le opzioni per l’apertura col puntatore, il timer, lo stato iniziale e l’avvio al login.

Per avviare StretchBar automaticamente, sposta l’app nella posizione in cui vuoi tenerla e attiva **Apri al login** dal menu della freccia. Puoi controllare l’avvio anche in **Impostazioni di Sistema → Generali → Elementi login ed estensioni**. Le preferenze si salvano localmente.

## Compilazione

Con Xcode e gli strumenti da riga di comando installati, dalla cartella del progetto esegui:

```bash
bash build.sh
open build/StretchBar.app
```

Il bundle locale contiene un binario universale con firma ad hoc. Il codice usa Swift, AppKit e ServiceManagement. La freccia è un pulsante nativo di larghezza fissa. In chiusura, uno spaziatore invisibile sposta le icone alla sua sinistra.

## Consumi

StretchBar non usa librerie esterne, connessioni di rete o polling del puntatore. Ascolta il movimento del mouse solo quando le icone sono nascoste e l’apertura automatica è attiva. In quello stato, la larghezza dello spaziatore dipende dal monitor più ampio collegato.
