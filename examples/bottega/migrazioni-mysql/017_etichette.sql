-- Le etichette dei prodotti («regalo», «fatto a mano»): un prodotto ne ha quante ne vuole e la stessa
-- etichetta sta su più prodotti. Chi va con chi lo dicono le righe di prodotti_etichette, la tabella
-- di mezzo, che non ha una classe: è il legame molti a molti di TSchedaTecnica (context.xml).
-- Le due etichette di partenza prendono il numero dalla base: così il file è lo stesso di PostgreSQL,
-- dove scriverlo qui lascerebbe indietro il contatore.
create table etichette (
  id integer primary key auto_increment,
  nome varchar(200) not null unique
) default charset=utf8mb4 collate=utf8mb4_bin;
create table prodotti_etichette (
  prodotto_id integer not null,
  etichetta_id integer not null,
  primary key (prodotto_id, etichetta_id)
) default charset=utf8mb4 collate=utf8mb4_bin;
create index prodotti_etichette_etichetta on prodotti_etichette (etichetta_id);
insert into etichette (nome) values ('fatto a mano');
insert into etichette (nome) values ('regalo');
insert into prodotti_etichette (prodotto_id, etichetta_id)
  select p.id, e.id from prodotti p, etichette e where e.nome = 'fatto a mano' and p.id in (1, 2);
insert into prodotti_etichette (prodotto_id, etichetta_id)
  select p.id, e.id from prodotti p, etichette e where e.nome = 'regalo' and p.id = 2;
