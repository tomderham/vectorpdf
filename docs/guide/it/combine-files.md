<!-- keywords: combinare, unire, fondere, accodare, più file, un solo PDF, immagini in PDF, foto, convertire, creare PDF, combine, merge, join, append, several files, one PDF, images to PDF, pictures, photos, JPEG, PNG, HEIC, TIFF, convert, create PDF, bind -->
<!-- source: a4db8125f1cb -->

# Combinare file in un unico PDF

Puoi creare un unico PDF da più PDF e immagini, oppure trasformare una singola immagine in un PDF. I file che combini non vengono modificati.

1. Scegli File > Combine Files into PDF. Non è necessario che sia aperto un documento.
2. Trascina PDF e immagini nell'elenco, oppure fai clic su Add Files.
3. Trascina i file nell'ordine che preferisci. Per spostare o rimuovere i file puoi anche fare clic su di essi con il tasto destro.
4. Se un PDF è bloccato, fai clic su Enter Password. Il PDF combinato non avrà una password. Per aggiungerne una, consulta [Password e codifica](passwords.md).
5. Fai clic su Combine, quindi scegli dove salvare. Il nuovo PDF si apre quando è pronto.

Per aggiungere pagine a un documento già aperto, usa [Insert Pages from PDF](pages.md#other-page-commands).

## Immagini

Puoi aggiungere immagini JPEG, PNG, HEIC, TIFF e della maggior parte degli altri formati. Ognuna diventa una pagina, e un TIFF con più pagine ne genera altrettante.

In **Page size for pictures**, scegli:

- **A4 o US Letter:** l'immagine viene centrata e occupa quanto più spazio possibile nella pagina, che viene orientata in base all'immagine. Le immagini piccole non vengono ingrandite.
- **Same as Picture:** la pagina ha le dimensioni dell'immagine.

Le immagini JPEG vengono inserite così come sono, senza perdita di qualità. Se le immagini sono scansioni, VectorPDF può [riconoscerne il testo](scanned-pages.md) una volta aperto il PDF.

## La struttura

**Add each file's name to the outline** assegna a ogni file una voce nella [struttura](outline-and-thumbnails.md), con la struttura del file stesso al di sotto. Disattiva l'opzione per mantenere solo le strutture dei file, una dopo l'altra.

## Che cosa viene mantenuto

Link, commenti, annotazioni, campi dei moduli e livelli vengono inclusi con ogni PDF. Se due moduli hanno un campo con lo stesso nome, uno viene rinominato in modo che ciascuno mantenga il proprio valore.

Questi elementi non vengono mantenuti:

- **Firme digitali:** una firma copre solo il file in cui è stata apposta, quindi non è valida in quello combinato.
- **Etichette di pagina:** come i, ii, iii. Le pagine sono numerate a partire da 1.
- **File allegati,** a meno che non siano allegati a una pagina.
- **Modifiche non salvate** in un documento aperto. Salvalo prima.
