-- I vincoli che le tabelle non avevano: chiavi esterne (fk_TABELLA_COLONNA, come le chiama la bozza di
-- --schema), not null dove il sito scrive sempre un valore, una tariffa sola per zona e codice. Che le
-- righe già scritte li rispettino l'ha controllato il passo 018 (constraintcheck.pas).
-- ordini.paese non ha una chiave esterna: un paese può sparire, e l'ordine resta col suo codice.
-- Nessun «on delete»: chi toglie una riga che altre nominano è rifiutato. Il sito non lo fa mai: un
-- prodotto si toglie dalla vendita, una categoria solo se è vuota.
alter table categorie
  alter column slug set not null,
  alter column nome set not null;
alter table prodotti
  alter column nome set not null,
  alter column prezzo set not null,
  alter column giacenza set not null,
  alter column in_vendita set not null,
  add constraint fk_prodotti_categoria_id foreign key (categoria_id) references categorie (id);
alter table caratteristiche
  add constraint fk_caratteristiche_prodotto_id foreign key (prodotto_id) references prodotti (id);
alter table foto
  add constraint fk_foto_prodotto_id foreign key (prodotto_id) references prodotti (id);
alter table ordini_righe
  alter column ordine_id set not null,
  add constraint fk_ordini_righe_ordine_id foreign key (ordine_id) references ordini (id),
  add constraint fk_ordini_righe_prodotto_id foreign key (prodotto_id) references prodotti (id);
alter table prodotti_etichette
  add constraint fk_prodotti_etichette_prodotto_id foreign key (prodotto_id) references prodotti (id),
  add constraint fk_prodotti_etichette_etichetta_id foreign key (etichetta_id) references etichette (id);
alter table utenti
  alter column nome set not null,
  alter column impronta set not null,
  alter column ruolo set not null,
  alter column attivo set not null;
create unique index tariffe_zona_codice on tariffe (zona, codice);
