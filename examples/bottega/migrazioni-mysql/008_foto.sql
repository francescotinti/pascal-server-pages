-- Le foto caricate: una riga per foto, nell'ordine in cui il negozio le mostra. I file hanno il numero
-- della riga nel nome; originale è il file tenuto per rifare le misure. E lo slug di un prodotto è unico.
create table foto (
  id integer primary key auto_increment,
  prodotto_id integer,
  ordine integer,
  originale text
) default charset=utf8mb4 collate=utf8mb4_bin;
create index foto_prodotto on foto (prodotto_id, ordine);
create unique index prodotti_slug on prodotti (slug);
