-- I vincoli che le tabelle non avevano: chiavi esterne (fk_TABELLA_COLONNA, come le chiama la bozza di
-- --schema), not null dove il sito scrive sempre un valore, una tariffa sola per zona e codice. Che le
-- righe già scritte li rispettino l'ha controllato il passo 018 (constraintcheck.pas).
-- ordini.paese non ha una chiave esterna: un paese può sparire, e l'ordine resta col suo codice.
-- Nessun «on delete»: chi toglie una riga che altre nominano è rifiutato. Il sito non lo fa mai: un
-- prodotto si toglie dalla vendita, una categoria solo se è vuota.
-- SQLite non sa aggiungere un vincolo a una tabella che c'è: la tabella si rifà (nuova, copia, via la
-- vecchia, nome di prima, indici). Le chiavi esterne sono accese e qui dentro non si possono spegnere (il
-- PRAGMA in una transazione non vale), quindi conta l'ordine: prima i padri, quando nessuno li nomina
-- ancora, poi i figli, che nominano il padre già rifatto. Chi un giorno rifarà una tabella ormai nominata
-- da altre deve rifare con lei anche quelle. I numeri delle righe si copiano, e la numerazione continua.
create table categorie_nuova (
  id integer primary key,
  ordine integer,
  slug text not null unique,
  nome text not null,
  descrizione text,
  versione integer not null default 0
);
insert into categorie_nuova (id, ordine, slug, nome, descrizione, versione)
  select id, ordine, slug, nome, descrizione, versione from categorie;
drop table categorie;
alter table categorie_nuova rename to categorie;

create table prodotti_nuova (
  id integer primary key,
  categoria_id integer,
  nome text not null,
  descrizione text,
  prezzo integer not null,
  prezzo_offerta integer,
  offerta_dal text,
  offerta_al text,
  peso_g integer,
  giacenza integer not null,
  arrivato text,
  colore text,
  slug text,
  indirizzo text,
  in_vendita integer not null,
  constraint fk_prodotti_categoria_id foreign key (categoria_id) references categorie (id)
);
insert into prodotti_nuova (id, categoria_id, nome, descrizione, prezzo, prezzo_offerta, offerta_dal, offerta_al,
    peso_g, giacenza, arrivato, colore, slug, indirizzo, in_vendita)
  select id, categoria_id, nome, descrizione, prezzo, prezzo_offerta, offerta_dal, offerta_al,
    peso_g, giacenza, arrivato, colore, slug, indirizzo, in_vendita from prodotti;
drop table prodotti;
alter table prodotti_nuova rename to prodotti;
create index prodotti_categoria on prodotti (categoria_id);
create unique index prodotti_slug on prodotti (slug);

create table caratteristiche_nuova (
  id integer primary key,
  prodotto_id integer,
  ordine integer,
  nome text,
  valore text,
  constraint fk_caratteristiche_prodotto_id foreign key (prodotto_id) references prodotti (id)
);
insert into caratteristiche_nuova (id, prodotto_id, ordine, nome, valore)
  select id, prodotto_id, ordine, nome, valore from caratteristiche;
drop table caratteristiche;
alter table caratteristiche_nuova rename to caratteristiche;
create index caratteristiche_prodotto on caratteristiche (prodotto_id);

create table foto_nuova (
  id integer primary key,
  prodotto_id integer,
  ordine integer,
  originale text,
  constraint fk_foto_prodotto_id foreign key (prodotto_id) references prodotti (id)
);
insert into foto_nuova (id, prodotto_id, ordine, originale) select id, prodotto_id, ordine, originale from foto;
drop table foto;
alter table foto_nuova rename to foto;
create index foto_prodotto on foto (prodotto_id, ordine);

create table ordini_righe_nuova (
  id integer primary key,
  ordine_id integer not null,
  prodotto_id integer,
  nome text,
  quanti integer,
  prezzo_cent integer,
  constraint fk_ordini_righe_ordine_id foreign key (ordine_id) references ordini (id),
  constraint fk_ordini_righe_prodotto_id foreign key (prodotto_id) references prodotti (id)
);
insert into ordini_righe_nuova (id, ordine_id, prodotto_id, nome, quanti, prezzo_cent)
  select id, ordine_id, prodotto_id, nome, quanti, prezzo_cent from ordini_righe;
drop table ordini_righe;
alter table ordini_righe_nuova rename to ordini_righe;
create index righe_ordine on ordini_righe (ordine_id);

create table prodotti_etichette_nuova (
  prodotto_id integer not null,
  etichetta_id integer not null,
  primary key (prodotto_id, etichetta_id),
  constraint fk_prodotti_etichette_prodotto_id foreign key (prodotto_id) references prodotti (id),
  constraint fk_prodotti_etichette_etichetta_id foreign key (etichetta_id) references etichette (id)
);
insert into prodotti_etichette_nuova (prodotto_id, etichetta_id) select prodotto_id, etichetta_id from prodotti_etichette;
drop table prodotti_etichette;
alter table prodotti_etichette_nuova rename to prodotti_etichette;
create index prodotti_etichette_etichetta on prodotti_etichette (etichetta_id);

create table utenti_nuova (
  id integer primary key,
  nome text not null unique,
  impronta text not null,
  ruolo text not null,
  attivo integer not null,
  creato text,
  ultimo_accesso text,
  email text,
  versione integer
);
insert into utenti_nuova (id, nome, impronta, ruolo, attivo, creato, ultimo_accesso, email, versione)
  select id, nome, impronta, ruolo, attivo, creato, ultimo_accesso, email, versione from utenti;
drop table utenti;
alter table utenti_nuova rename to utenti;
create unique index utenti_email on utenti (email);

-- un vincolo su più colonne è un indice unico: la tabella resta com'è
create unique index tariffe_zona_codice on tariffe (zona, codice);
