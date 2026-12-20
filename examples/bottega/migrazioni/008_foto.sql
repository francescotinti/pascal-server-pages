-- Le foto caricate: una riga per foto, nell'ordine in cui il negozio le mostra. I file hanno il numero
-- della riga nel nome; originale è il file tenuto per rifare le misure. E lo slug di un prodotto è unico.
create table if not exists foto (
  id integer primary key,
  prodotto_id integer,
  ordine integer,
  originale text
);
create index if not exists foto_prodotto on foto (prodotto_id, ordine);
create unique index if not exists prodotti_slug on prodotti (slug);
