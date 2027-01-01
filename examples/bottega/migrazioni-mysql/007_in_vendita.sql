-- Un prodotto non si cancella: si toglie dalla vendita.
alter table prodotti add column in_vendita integer;
