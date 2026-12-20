-- run-if-zero: select count(*) from pragma_table_info('utenti') where name = 'email'
-- Recupero della parola per posta: l'indirizzo di ogni utente (facoltativo) e un numero che cresce a ogni
-- cambio di parola (le sessioni aperte con quella di prima non valgono più).
alter table utenti add column email text;
alter table utenti add column versione integer;
