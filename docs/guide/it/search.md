<!-- keywords: cercare, ricerca, trova, trova successivo, maiuscole e minuscole, parola intera, ricerca intelligente, schemi ignorati, espressione regolare, tag, ricerche recenti, cronologia ricerche, sezione, struttura, indice, lato destro, accanto alla struttura, spostare la ricerca, tutti i pannelli, ogni pannello, altri pannelli, sezione successiva, sezione precedente, solo sezioni, comprimere, nascondere i risultati, cercare in tutti i pannelli, pertinenza, più pertinenti, combinare le sezioni, stesso numero, risultati mancanti, nessun risultato, percorso della sezione, gerarchia, mostrare nella struttura, emendamento, standard, search, find, find next, match case, whole word, smart search, ignored patterns, regular expression, regex, tags, recent searches, search history, section, outline, table of contents, right side, beside the outline, move search, all tabs, every tab, other tabs, next section, previous section, sections only, collapse, hide results, find in all tabs, relevance, ranked, most relevant, combine sections, same number, missing results, no results, section path, breadcrumb, hierarchy, show in outline, amendment, standard, PDF -->
<!-- source: 11b488d9dd54 -->

# Cercare in un documento

## Trovare del testo

1. Premi ⌘F. VectorPDF mostra il pannello Search nella barra laterale, oppure a destra della finestra se l’hai [spostato lì](#see-results-beside-the-outline).
2. Digita ciò che stai cercando. I risultati compaiono man mano che vengono trovati, a partire dalla pagina in cui ti trovi.

I risultati sono elencati per pagina, ciascuno con il testo circostante, e ogni corrispondenza viene evidenziata nel documento. In un documento con una [struttura](outline-and-thumbnails.md), i risultati sono anche raggruppati per la sezione in cui si trovano. Il nome della sezione resta in cima all’elenco mentre scorri i suoi risultati. Per vedere [di quali sezioni più ampie fa parte](#see-where-a-section-is), tieni il puntatore sopra il nome o fai clic su di esso con il tasto destro.

## Spostarsi tra i risultati

| Per | Esegui questa operazione |
| --- | --- |
| Andare al risultato successivo | Premi Return o ⌘G, oppure fai clic sulla freccia giù |
| Andare al risultato precedente | Premi ⇧Return o ⇧⌘G, oppure fai clic sulla freccia su |
| Andare a un risultato qualsiasi | Fai clic su di esso |
| Scorrere l'elenco | Fai clic su un risultato, quindi premi i tasti freccia |
| Andare al primo risultato della sezione successiva | Premi ⌥⌘G o ⌥Return, oppure ⌥ con un tasto freccia nell’elenco |
| Andare al primo risultato della sezione precedente | Premi ⇧⌥⌘G o ⇧⌥Return |
| Andare al primo risultato di una sezione | Fai clic sul nome della sezione |

Fai clic con il tasto destro su un risultato per [creare un ancoraggio](anchors.md) o per aprirlo in una nuova finestra.

### Vedere dove si trova una sezione {#see-where-a-section-is}

Fai clic con il tasto destro sul nome di una sezione nei risultati per vedere dove si trova nella struttura: le sezioni di cui fa parte, dall’alto verso il basso, poi la sezione stessa. Scegline una per andare al suo titolo. Il menu contiene anche:

- **Show in Outline:** apre la struttura nella barra laterale e seleziona la sezione, senza spostare la pagina.
- **Copy Section Path:** copia i nomi di tutti i livelli.
- **Hide Results** o **Show Results:** chiude o apre i risultati della sezione nell’elenco.

Puoi anche tenere il puntatore sopra il nome per vedere lo stesso percorso. Quando le sezioni di più pannelli sono [combinate](#standards-and-their-amendments), il menu mostra il percorso di ogni pannello.

### Vedere solo le sezioni {#see-just-the-sections}

Quando una ricerca trova molti risultati, può essere più facile spostarsi tra le sezioni che li contengono. Fai clic sul triangolo accanto al nome di una sezione per nasconderne o mostrarne i risultati; il numero accanto al nome indica quanti ne ha. Per nascondere i risultati di tutte le sezioni, fai clic sul pulsante delle opzioni accanto al campo di ricerca e scegli Show Sections Only, quindi apri le sezioni che ti interessano. La sezione con il risultato attuale è evidenziata mentre i suoi risultati sono nascosti.

## Vedere i risultati accanto alla struttura {#see-results-beside-the-outline}

Per vedere contemporaneamente i risultati e la struttura, fai clic sul pulsante delle opzioni accanto al campo di ricerca e scegli Show Search on Right. La ricerca si sposta sul lato destro della finestra e la barra laterale mostra la struttura, oppure le miniature delle pagine se il documento non ha una struttura. Ogni voce della struttura con dei risultati ne mostra il numero, e il conteggio della sezione con il risultato attuale è evidenziato. Una sezione con le sottosezioni nascoste conta anche i risultati al loro interno. Fai clic su una voce della struttura e l’elenco dei risultati scorre fino ai risultati di quella sezione (o a quelli delle sue sottosezioni, se non ne ha di propri), mentre la pagina mostra il titolo della sezione; il risultato attuale resta lo stesso finché non fai clic su uno.

Tutti i pannelli di una finestra tengono la ricerca sullo stesso lato: se la sposti in un pannello, si sposta anche negli altri. Una nuova finestra la mette dove l’hai spostata l’ultima volta, e un [gruppo di pannelli](favorites-and-tab-groups.md#tab-groups) ricorda il lato della sua finestra. Per riportarla nella barra laterale, scegli di nuovo Show Search on Right per disattivarla. Per nasconderla mentre è a destra, fai clic sul pulsante di chiusura (×) accanto. Per mostrarla di nuovo, premi ⌘F oppure fai clic sul pulsante Search in cima alla barra laterale.

La ricerca condivide il lato destro con l’[Inspector](rulers-and-inspector.md#the-inspector). Quando sono aperti entrambi, passa dall’uno all’altro con i pulsanti Search e Inspector in alto.

## Cercare in tutti i pannelli di una finestra {#search-all-the-tabs-in-a-window}

Per cercare in tutti i documenti aperti come pannelli nella finestra:

1. Premi ⇧⌘F, oppure scegli Edit > Find > Find in All Tabs. Se la finestra ha più di un pannello, puoi anche scegliere All Tabs dal menu a comparsa Search sotto il campo di ricerca.
2. Digita ciò che stai cercando. VectorPDF cerca nei pannelli uno dopo l’altro e mostra i risultati man mano che li trova.

Quando la ricerca in tutti i pannelli è terminata, i risultati vengono messi in ordine di pertinenza. Sono raggruppati per sezione, come in un singolo documento, con le sezioni più pertinenti per prime:

- Le sezioni in cui il testo compare più fittamente, in rapporto alla loro lunghezza, vengono per prime.
- Tra le sezioni con una densità simile, una sezione sale quando altre sezioni che contengono il testo vi fanno riferimento, ad esempio con “see 9.4.2.1”. Di solito questo porta la sezione che specifica qualcosa davanti a quelle che si limitano a menzionarla.

All’interno di una sezione i risultati restano in ordine di pagina. Sotto il nome di ogni sezione è indicato il pannello in cui si trova. In un documento senza struttura i risultati sono raggruppati per pagina.

La ricerca mostra gli stessi risultati in ogni pannello della finestra, ovunque si trovi, quindi restano visibili quando cambi pannello. Fai clic su un risultato per portare in primo piano il suo pannello e raggiungerlo. Return e ⌘G vanno al risultato successivo dell’elenco, e ⌥⌘G alla sezione successiva, cambiando pannello quando serve. Per scorrere una dopo l’altra le sezioni più pertinenti, scegli Show Sections Only dal pulsante delle opzioni e premi ⌥⌘G. Ogni pannello evidenzia anche i propri risultati, e il suo pannello Search li elenca.

Se aggiungi un pannello alla finestra, o se il documento di un pannello cambia, VectorPDF cerca di nuovo in tutti i pannelli. Quando chiudi un pannello, i suoi risultati vengono rimossi.

La ricerca include anche il testo riconosciuto nelle pagine scansionate. Le scansioni e le immagini non ancora riconosciute vengono riconosciute in background dopo la ricerca, e le loro corrispondenze si aggiungono ai risultati man mano che vengono trovate. Se il documento di un pannello è ancora in fase di apertura, VectorPDF lo attende per qualche secondo, poi ti avvisa se non è stato incluso nella ricerca. Fai clic su Search Again quando è aperto.

La prima ricerca in un documento lungo richiede un po’ più di tempo per l’ordinamento, mentre VectorPDF legge come le sue sezioni rimandano l’una all’altra. Le ricerche successive usano ciò che ha già letto.

### Gli standard e i loro emendamenti {#standards-and-their-amendments}

Gli emendamenti di uno standard numerano le modifiche in base alle clausole che cambiano, quindi 9.4.2.1 in un emendamento è una modifica a 9.4.2.1 dello standard. Per vederli insieme, fai clic sul pulsante delle opzioni accanto al campo di ricerca e scegli Combine Sections with the Same Number. Le sezioni con lo stesso numero in pannelli diversi compaiono allora come una sola, con sotto i risultati di ogni pannello, e i riferimenti in un pannello contano per le sezioni di un altro.

L’opzione è disattivata a meno che tu non la attivi, perché le sezioni con lo stesso numero in documenti non correlati non sono la stessa cosa. La finestra la ricorda, e così un [gruppo di pannelli](favorites-and-tab-groups.md#tab-groups) salvato a partire da essa.

### Tornare a cercare in un solo documento

Premi ⌘F, oppure scegli This Document dal menu a comparsa Search. Ogni pannello della finestra torna a cercare lo stesso testo nel proprio documento, con i risultati in ordine di pagina.

## Cercare di nuovo qualcosa che hai già cercato

Ogni documento ricorda le ultime 10 ricerche per cui sei andato a un risultato. Per ripeterne una:

- Fai clic sulla lente nel campo di ricerca e sceglila, oppure
- Con il campo di ricerca vuoto, fai clic su di essa nell'elenco Recent Searches sotto il campo.

VectorPDF va al risultato più vicino. Per dimenticare le ricerche di un documento, scegli Clear Recent Searches dalla lente oppure fai clic su Clear sopra l'elenco. Anche applicare oscuramenti a un documento ne cancella le ricerche recenti.

## Opzioni di ricerca {#search-options}

I pulsanti sotto il campo di ricerca cambiano il modo in cui il testo viene confrontato. Ognuno è evidenziato quando è attivo:

- **Match Case:** trova solo il testo con le stesse maiuscole e minuscole.
- **Whole Word:** non trova corrispondenze all'interno di parole più lunghe.
- **Smart** (Smart Search): è attiva a meno che tu non la disattivi. Spazi, trattini, lineette e interruzioni di riga sono considerati equivalenti, quindi “end-to-end” trova anche “end to end”, persino tra una riga e l'altra. Anche le virgolette dritte e quelle tipografiche sono considerate equivalenti.

Se non riesci a trovare qualcosa, controlla prima questo: Match Case e Whole Word escludono dei risultati quando sono attivi, e lo stesso succede se disattivi Smart.

Per cambiare il modo in cui i risultati sono elencati, fai clic sul pulsante delle opzioni accanto al campo di ricerca:

- **Show Sections Only:** nasconde i risultati di ogni sezione, lasciando l’elenco delle sezioni. Consulta [Vedere solo le sezioni](#see-just-the-sections).
- **Show Search on Right:** sposta la ricerca dalla barra laterale alla destra della finestra, così puoi vederla [accanto alla struttura](#see-results-beside-the-outline).

## Ignorare gli elementi di disturbo nel testo {#ignore-clutter-in-the-text}

Alcuni documenti inseriscono indicatori all'interno delle frasi, come i numeri delle citazioni, che impediscono di trovare una frase. Smart Search può ignorarli.

1. Scegli VectorPDF > Settings, quindi fai clic su Advanced.
2. Accanto a Ignored Search Patterns, fai clic su Edit.
3. Aggiungi uno degli schemi predefiniti o una tua espressione regolare, e attivalo.

Gli schemi predefiniti coprono le citazioni numeriche come [12], i simboli di marchio registrato, la paginazione con asterisco come *123 e i tag di commento IEEE 802.11.

## Documenti scansionati

Le pagine scansionate non contengono testo da cercare finché non vengono riconosciute. Consulta [Cercare e selezionare il testo nelle pagine scansionate](scanned-pages.md).
