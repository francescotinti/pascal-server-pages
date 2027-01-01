-- L'area riservata: chi entra (della parola d'ordine solo l'impronta) e il registro di chi ha fatto che cosa.
-- Le date sono l'ora del posto, senza fuso, come in ordini.
create table utenti (
  id integer primary key auto_increment,
  nome varchar(40) unique,
  impronta text,
  ruolo text,
  attivo integer,
  creato datetime,
  ultimo_accesso datetime
) default charset=utf8mb4 collate=utf8mb4_bin;

create table registro (
  id integer primary key auto_increment,
  quando datetime,
  utente_id integer,
  utente_nome text,
  azione text,
  oggetto text,
  dettaglio text,
  indirizzo text
) default charset=utf8mb4 collate=utf8mb4_bin;
