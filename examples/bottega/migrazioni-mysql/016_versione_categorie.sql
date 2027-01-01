-- La versione di una categoria: un numero che sale a ogni scrittura della riga. Il modulo dell'area
-- la porta con sé, e chi salva una scheda che un altro ha cambiato nel frattempo è rifiutato (il
-- blocco ottimistico: TCategoria la dichiara con Version nel suo Mapping).
alter table categorie add column versione integer not null default 0;
