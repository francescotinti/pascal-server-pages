-- L'indirizzo di posta di un utente è unico (chi non ce l'ha ha NULL, che si può ripetere). Il file 006 di
-- SQLite crea anche la tabella «recuperi», che il sito non usa più (i collegamenti monouso stanno in
-- psp_once, passo 012): in una base nuova non serve.
create unique index utenti_email on utenti (email);
