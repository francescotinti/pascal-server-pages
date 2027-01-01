-- I vincoli che le tabelle non avevano: chiavi esterne (fk_TABELLA_COLONNA, come le chiama la bozza di
-- --schema), not null dove il sito scrive sempre un valore, una tariffa sola per zona e codice. Che le
-- righe già scritte li rispettino l'ha controllato il passo 018 (constraintcheck.pas).
-- ordini.paese non ha una chiave esterna: un paese può sparire, e l'ordine resta col suo codice.
-- Nessun «on delete»: chi toglie una riga che altre nominano è rifiutato. Il sito non lo fa mai: un
-- prodotto si toglie dalla vendita, una categoria solo se è vuota.
-- Qui ogni «alter» si conferma da sé, perciò uno solo per tabella: o passa tutto o niente di quella tabella.
-- «modify» riscrive la colonna intera: il tipo va ripetuto, l'unique del nome e dello slug resta. Zona e
-- codice di una tariffa diventano varchar, perché una colonna text non può stare in un indice unico.
alter table categorie
  modify slug varchar(190) not null,
  modify nome text not null;
alter table prodotti
  modify nome text not null,
  modify prezzo integer not null,
  modify giacenza integer not null,
  modify in_vendita integer not null,
  add constraint fk_prodotti_categoria_id foreign key (categoria_id) references categorie (id);
alter table caratteristiche
  add constraint fk_caratteristiche_prodotto_id foreign key (prodotto_id) references prodotti (id);
alter table foto
  add constraint fk_foto_prodotto_id foreign key (prodotto_id) references prodotti (id);
alter table ordini_righe
  modify ordine_id integer not null,
  add constraint fk_ordini_righe_ordine_id foreign key (ordine_id) references ordini (id),
  add constraint fk_ordini_righe_prodotto_id foreign key (prodotto_id) references prodotti (id);
alter table prodotti_etichette
  add constraint fk_prodotti_etichette_prodotto_id foreign key (prodotto_id) references prodotti (id),
  add constraint fk_prodotti_etichette_etichetta_id foreign key (etichetta_id) references etichette (id);
alter table utenti
  modify nome varchar(40) not null,
  modify impronta text not null,
  modify ruolo text not null,
  modify attivo integer not null;
alter table tariffe
  modify zona varchar(40),
  modify codice varchar(40),
  add unique index tariffe_zona_codice (zona, codice);
