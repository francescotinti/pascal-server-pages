# Prossime attività

Aggiornato il 2026-12-08. Da confermare con l'utente, in ordine:

1. Controllare se le pull request #313 o #324 di `remobjects/pascalscript` sono entrate: in quel caso
   aggiornare `pascalscript.version`, togliere la patch, rieseguire test ed esperimenti 01 e 04.
2. Mancanze trovate scrivendo `examples/emporio` (dettagli in `HISTORY.md`), in ordine di peso:
   a. il token dei moduli apre una sessione a ogni visitatore: 10 000 visite senza cookie a una pagina di
      prodotto esauriscono le sessioni e bloccano i nuovi visitatori (misurato). Serve un token che non
      occupi memoria sul server (cookie firmato);
   b. una sola istruzione SQL aperta per volta: cicli annidati solo passando per array;
   c. indirizzi con parametri e codice comune prima di ogni pagina;
   d. funzioni mancanti: numero casuale o identificativo non prevedibile, ultimo id inserito, importi e
      decimali con la virgola, controlli dei campi dei moduli, invio di email.
   Da fare anche: guardare il sito in un browser (aspetto e JavaScript non sono stati verificati).
3. Installazione come servizio di sistema su una macchina di prova (serve root), con nginx e HTTPS.
4. Dati: certificati client verso la base; basi in sola lettura.
5. Cancellare ed elencare dalle pagine i file caricati.
6. Codice all'avvio di ogni sessione.
7. Altre piattaforme (ARM64, Windows, macOS).
8. Scegliere quali idee prese da Fano Framework fare (elenco in `ROADMAP.md`, fase 6): le più vicine alle
   pagine sono indirizzi con parametri, codice comune prima di ogni pagina, validazione dei moduli.
9. Ripetere la prova di carico, più lunga, sul programma attuale: in quella di due ore la memoria è salita
   lentamente per un'ora e mezza prima di fermarsi.

Da segnalare a chi mantiene il plugin Active Mind (novità del formato dopo il suo supporto ai `.psp`):
`<!--#include file|virtual-->`, oggetti `Application` e `DB`, metodi nuovi di `Request`, `Response`
(ultimo: `Flush`), `Server`, `Session`, le funzioni di utilità, e le variabili aggiunte dal programma con `pspbean`
(dipendono dal sito: il plugin non può conoscerle dal solo `.psp`). Elenco completo in `MANUALE.md`.
