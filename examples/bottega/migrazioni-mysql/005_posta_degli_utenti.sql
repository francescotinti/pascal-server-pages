-- Recupero della parola per posta: l'indirizzo di ogni utente (facoltativo) e un numero che cresce a ogni
-- cambio di parola (le sessioni aperte con quella di prima non valgono più).
alter table utenti add column email varchar(190);
alter table utenti add column versione integer;
