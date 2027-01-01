-- Spedizioni e ordini: i paesi serviti con la loro zona, le tariffe per zona, gli ordini e le loro righe.
-- «creato» è l'ora del posto, senza fuso: così la scrive e la rilegge il sito (TOrdine.Creato, TDateTime).
-- Gli importi valgono 0 se non scritti (l'ordine dimostrativo): un null si ordina in posti diversi da server a server.
create table paesi (codice varchar(8) primary key, nome text, zona text) default charset=utf8mb4 collate=utf8mb4_bin;

create table tariffe (
  id integer primary key auto_increment,
  zona text,
  codice text,
  nome text,
  descrizione text,
  base_cent integer,
  kg_cent integer,
  gratis_da_cent integer,
  giorni integer
) default charset=utf8mb4 collate=utf8mb4_bin;

create table ordini (
  id integer primary key auto_increment,
  codice varchar(40) unique,
  creato datetime,
  stato text,
  nome text, cognome text, email text, telefono text,
  indirizzo text, cap text, citta text, provincia text, paese text,
  note text,
  spedizione text, spedizione_cent integer default 0,
  pagamento text, supplemento_cent integer default 0,
  merce_cent integer default 0, totale_cent integer default 0
) default charset=utf8mb4 collate=utf8mb4_bin;

create table ordini_righe (
  id integer primary key auto_increment,
  ordine_id integer,
  prodotto_id integer,
  nome text,
  quanti integer,
  prezzo_cent integer
) default charset=utf8mb4 collate=utf8mb4_bin;
create index righe_ordine on ordini_righe (ordine_id);
