-- Il catalogo: categorie, prodotti e le loro caratteristiche.
-- «if not exists» c'è solo in questi primi file, perché esistono basi della bottega nate quando le
-- tabelle le creava global.psp: lì il file non fa nulla e risulta applicato. In un sito nuovo non serve.
create table if not exists categorie (
  id integer primary key,
  ordine integer,
  slug text unique,
  nome text,
  descrizione text
);

create table if not exists prodotti (
  id integer primary key,
  categoria_id integer,
  nome text,
  descrizione text,
  prezzo integer,
  prezzo_offerta integer,
  offerta_dal text,
  offerta_al text,
  peso_g integer,
  giacenza integer,
  arrivato text,
  colore text
);
create index if not exists prodotti_categoria on prodotti (categoria_id);

create table if not exists caratteristiche (
  id integer primary key,
  prodotto_id integer,
  ordine integer,
  nome text,
  valore text
);
create index if not exists caratteristiche_prodotto on caratteristiche (prodotto_id);
