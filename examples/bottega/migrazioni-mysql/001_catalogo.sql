-- Il catalogo su MySQL e MariaDB: categorie, prodotti e le loro caratteristiche.
-- Questa cartella è lo schema intero della bottega per una base nuova su uno dei due server; i numeri
-- sono quelli di migrazioni/ (SQLite), coi buchi 011, 012, 013 e 015 dei passi compilati (bottega.pas).
-- Un cambio dello schema è un file nuovo in ognuna delle tre cartelle.
-- varchar dove c'è una chiave o un indice: una colonna text non li può avere. utf8mb4_bin perché i testi
-- si confrontino e si ordinino come su SQLite: con la regola del server «Regalo» e «regalo», o «caffè» e
-- «caffe», sarebbero lo stesso valore per un unique.
-- Qui create e alter si confermano da sé: se un file si ferma a metà, si riparte da una base vuota.
create table categorie (
  id integer primary key auto_increment,
  ordine integer,
  slug varchar(190) unique,
  nome text,
  descrizione text
) default charset=utf8mb4 collate=utf8mb4_bin;

create table prodotti (
  id integer primary key auto_increment,
  categoria_id integer,
  nome text,
  descrizione text,
  prezzo integer,
  prezzo_offerta integer,
  offerta_dal date,
  offerta_al date,
  peso_g integer,
  giacenza integer,
  arrivato date,
  colore text
) default charset=utf8mb4 collate=utf8mb4_bin;
create index prodotti_categoria on prodotti (categoria_id);

create table caratteristiche (
  id integer primary key auto_increment,
  prodotto_id integer,
  ordine integer,
  nome text,
  valore text
) default charset=utf8mb4 collate=utf8mb4_bin;
create index caratteristiche_prodotto on caratteristiche (prodotto_id);
