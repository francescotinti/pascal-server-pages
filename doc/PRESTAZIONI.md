# Prestazioni: i due siti sui due compilatori

**Misure storiche, del 2026-12-09, non rifatte.** Confrontano la versione per Free Pascal, che ora sta sul ramo
`fpc`, con quella per Blaise, l'unica rimasta su `main`. Lo script che le rifà (`tests/prestazioni.sh`) e il server
per Free Pascal sono su quel ramo; la «bottega» misurata è quella di allora, con le viste senza classi.

Le stesse pagine dell'emporio (solo pagine, «Model 1») e della bottega (controller compilati e viste,
«Model 2») chieste al server compilato con Free Pascal e a quello compilato con Blaise. Misure del
2026-12-09, fatte con `tests/prestazioni.sh` (ramo `fpc`; in testa al file le opzioni).

## In breve

- **Emporio**: i due server sono vicini. Blaise è più veloce del 9% sulla pagina iniziale, più lento
  del 4% sulle schede prodotto e del 16% sul carrello.
- **Bottega**: Blaise è più lento del 18% sulle schede, del 22% sul carrello, e **va alla metà sulla
  pagina iniziale** (1 105 contro 2 158 richieste al secondo). La causa non è stata cercata.
- **Stabilità**: in 15 minuti di carico continuo per server, 17,9 milioni di richieste in tutto, nessuna
  risposta diversa da 2xx, nessuna caduta, velocità costante dalla prima all'ultima fetta (scarto
  massimo dalla media: 5%).
- **Memoria**: Free Pascal 14 MB, Blaise 26–27 MB (ha 24 thread dall'avvio). In nessuno dei quattro
  cresce in modo che conti: vedi sotto.

## Come è stata fatta

- Macchina: AMD Ryzen 9 7900X3D (24 processori logici), Fedora 44; cliente (`ab`) e server sulla
  stessa macchina, un server alla volta.
- Programmi: Free Pascal 3.2.3 (il `pspd` del ramo `fpc`), Blaise v0.16.2 (le misure sono di prima del passaggio alla v0.17.0-SNAPSHOT: non rifatte). Opzioni predefinite, senza
  `--dev` (pagine compilate una volta), `--quiet`; base SQLite nuova per ogni prova, col contenuto
  d'esempio che il sito crea da sé.
- Pagine, tutte di sola lettura: pagina iniziale, due schede prodotto, carrello (vuoto). 16 connessioni
  insieme, senza connessioni persistenti e senza cookie: ogni richiesta è una connessione nuova di un
  visitatore mai visto.
- **Prova breve**: per ogni pagina un giro di riscaldamento, poi tre da 5 000 richieste; nella tabella
  il giro di mezzo.
- **Prova lunga**: 15 minuti per server, le quattro pagine a rotazione in fette da 20 secondi; intanto
  un visitatore con la sua sessione mette un prodotto nel carrello e lo toglie (due moduli col token,
  circa 30 al secondo); memoria del server letta alla fine di ogni fetta.

## Prova breve

Richieste al secondo; fra parentesi il tempo entro cui arriva metà delle risposte e il 99%.

### Emporio

| Pagina | Free Pascal | Blaise | Blaise rispetto a Free Pascal |
|---|---|---|---|
| `/` | 4 120 (4 ms, 5 ms) | 4 572 (3 ms, 5 ms) | +11% |
| `/cancelleria/quaderno-cucito-a-mano` | 6 350 (2 ms, 4 ms) | 6 030 (3 ms, 4 ms) | −5% |
| `/casa/vaso-in-ceramica` | 6 362 (2 ms, 4 ms) | 6 164 (3 ms, 4 ms) | −3% |
| `/carrello.psp` | 7 802 (2 ms, 3 ms) | 6 525 (2 ms, 3 ms) | −16% |

### Bottega

| Pagina | Free Pascal | Blaise | Blaise rispetto a Free Pascal |
|---|---|---|---|
| `/` | 2 153 (7 ms, 10 ms) | 1 120 (14 ms, 18 ms) | −48% |
| `/cancelleria/quaderno-cucito-a-mano` | 5 052 (3 ms, 5 ms) | 4 214 (4 ms, 5 ms) | −17% |
| `/casa/vaso-in-ceramica` | 5 086 (3 ms, 5 ms) | 4 211 (4 ms, 5 ms) | −17% |
| `/carrello` | 6 302 (2 ms, 4 ms) | 5 029 (3 ms, 4 ms) | −20% |

I tre giri di ogni misura stanno entro il 3% l'uno dall'altro, tranne due giri dell'emporio su Free
Pascal (3 428 e 5 309, i primi della prova: il 17% sotto gli altri due).

## Prova lunga (15 minuti per server)

Richieste al secondo per pagina: media delle fette, e la fetta più lenta e la più veloce.

| Sito e pagina | Free Pascal: media (min–max) | Blaise: media (min–max) | Blaise rispetto a Free Pascal |
|---|---|---|---|
| Emporio `/` | 4 109 (3 966–4 214) | 4 498 (4 420–4 529) | +9% |
| Emporio scheda 1 | 6 260 (5 987–6 400) | 6 014 (5 935–6 054) | −4% |
| Emporio scheda 2 | 6 255 (6 159–6 352) | 6 035 (5 968–6 077) | −4% |
| Emporio carrello | 7 653 (7 363–7 783) | 6 437 (6 380–6 473) | −16% |
| Bottega `/` | 2 158 (2 145–2 166) | 1 105 (1 082–1 112) | −49% |
| Bottega scheda 1 | 5 044 (4 994–5 077) | 4 145 (4 107–4 172) | −18% |
| Bottega scheda 2 | 5 064 (5 042–5 083) | 4 143 (4 122–4 166) | −18% |
| Bottega carrello | 6 316 (6 266–6 358) | 4 942 (4 893–4 965) | −22% |

| | Emporio FP | Emporio Blaise | Bottega FP | Bottega Blaise |
|---|---|---|---|---|
| Richieste servite (circa) | 5,4 milioni | 5,1 milioni | 4,1 milioni | 3,2 milioni |
| Risposte non 2xx | 0 | 0 | 0 | 0 |
| 99% peggiore di una fetta | 6 ms | 5 ms | 10 ms | 19 ms |
| Moduli del visitatore che scrive, riusciti | 26 832 su 26 832 | 26 920 su 26 920 | 27 252 su 27 252 | 26 986 su 26 986 |
| Memoria all'avvio | 9,6 MB | 15,7 MB | 10,3 MB | 16,3 MB |
| Memoria dopo la prima fetta | 13,5 MB | 25,8 MB | 13,5 MB | 27,1 MB |
| Memoria a metà | 13,8 MB | 25,5 MB | 13,8 MB | 26,6 MB |
| Memoria alla fine | 13,8 MB | 26,0 MB | 13,8 MB | 27,2 MB |
| Memoria massima vista | 14,1 MB | 26,0 MB | 13,9 MB | 27,2 MB |
| Thread alla fine | 2 | 24 | 2 | 24 |

**Memoria.** Su Free Pascal sale nei primi due minuti e poi oscilla fra 13,8 e 14,0 MB. Su Blaise
oscilla di mezzo megabyte secondo la pagina in corso, e a parità di pagina sale piano: sulla pagina
iniziale da 25,80 a 26,02 MB (emporio) e da 27,08 a 27,17 MB (bottega) in 15 minuti, cioè meno di un
decimo di byte a richiesta. È la stessa salita lenta coi thread predefiniti già vista con PostgreSQL e
MySQL (`doc/STATO.md`): quindici minuti non bastano a dire se si ferma.

## Che cosa queste misure non dicono

- **Scritture nella base**: nessuna. Il visitatore che scrive tocca solo la sua sessione; ordini,
  accesso all'area riservata e foto caricate non sono misurati. Il limite noto di SQLite sotto
  scritture continue è in `NEXT_SESSION.md`.
- **Connessioni persistenti**: non usate; con `ab -k` i numeri sarebbero più alti per tutti e due.
- **Rete e proxy**: cliente e server sulla stessa macchina, senza nginx davanti.
- **Visitatori che tornano**: ogni richiesta arriva senza cookie; un visitatore con la sua sessione è
  solo quello che scrive.
- **Perché la pagina iniziale della bottega su Blaise va alla metà**: non indagato. È la pagina con più
  istruzioni SQL e più cicli nelle viste; l'ipotesi più semplice è l'interprete delle pagine, che su
  Blaise è scritto da noi, ma non è dimostrata.
- **Una macchina sola, una prova sola per server**: differenze di pochi punti percentuali non sono
  significative.
- PostgreSQL e MySQL: una pagina sola con una select, misurata in `doc/STATO.md`.
