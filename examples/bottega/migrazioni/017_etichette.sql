-- Le etichette dei prodotti («regalo», «fatto a mano»): un prodotto ne ha quante ne vuole e la stessa
-- etichetta sta su più prodotti. Chi va con chi lo dicono le righe di prodotti_etichette, la tabella
-- di mezzo, che non ha una classe: è il legame molti a molti di TSchedaTecnica (context.xml).
create table if not exists etichette (
  id integer primary key,
  nome text not null unique
);
create table if not exists prodotti_etichette (
  prodotto_id integer not null,
  etichetta_id integer not null,
  primary key (prodotto_id, etichetta_id)
);
create index if not exists prodotti_etichette_etichetta on prodotti_etichette (etichetta_id);
insert into etichette (id, nome) values (1, 'fatto a mano');
insert into etichette (id, nome) values (2, 'regalo');
insert into prodotti_etichette (prodotto_id, etichetta_id) select id, 1 from prodotti where id in (1, 2);
insert into prodotti_etichette (prodotto_id, etichetta_id) select id, 2 from prodotti where id = 2;
