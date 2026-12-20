-- run-if-zero: select count(*) from pragma_table_info('prodotti') where name = 'in_vendita'
-- Un prodotto non si cancella: si toglie dalla vendita. Quelli che c'erano sono tutti in vendita.
alter table prodotti add column in_vendita integer;
update prodotti set in_vendita = 1;
