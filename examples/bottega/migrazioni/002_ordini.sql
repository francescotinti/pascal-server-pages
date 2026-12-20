-- Spedizioni e ordini: i paesi serviti con la loro zona, le tariffe per zona, gli ordini e le loro righe.
create table if not exists paesi (codice text primary key, nome text, zona text);

create table if not exists tariffe (
  id integer primary key,
  zona text,
  codice text,
  nome text,
  descrizione text,
  base_cent integer,
  kg_cent integer,
  gratis_da_cent integer,
  giorni integer
);

create table if not exists ordini (
  id integer primary key,
  codice text unique,
  creato text,
  stato text,
  nome text, cognome text, email text, telefono text,
  indirizzo text, cap text, citta text, provincia text, paese text,
  note text,
  spedizione text, spedizione_cent integer,
  pagamento text, supplemento_cent integer,
  merce_cent integer, totale_cent integer
);

create table if not exists ordini_righe (
  id integer primary key,
  ordine_id integer,
  prodotto_id integer,
  nome text,
  quanti integer,
  prezzo_cent integer
);
create index if not exists righe_ordine on ordini_righe (ordine_id);
