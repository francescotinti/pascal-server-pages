-- run-if-zero: select count(*) from pragma_table_info('prodotti') where name = 'slug'
-- Indirizzi dei prodotti per i motori di ricerca: lo «slug» ricavato dal nome e l'indirizzo completo,
-- categoria/slug. Li riempie global.psp all'avvio, per i prodotti che non li hanno.
-- La riga in testa esegue il file solo se la colonna manca: una base nata prima delle migrazioni l'ha già.
alter table prodotti add column slug text;
alter table prodotti add column indirizzo text;
