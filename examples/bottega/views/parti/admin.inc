<nav class="admin" aria-label="Amministrazione">
  <b>Amministrazione</b>
<% if Utente.Puo('ordini') then begin %>  <a href="admin/ordini">Ordini</a><% end; %>
<% if Utente.Puo('riepilogo') then begin %>  <a href="admin/riepilogo">Riepilogo</a><% end; %>
<% if Utente.Puo('prodotti') then begin %>  <a href="admin/prodotti">Prodotti</a><% end; %>
<% if Utente.Puo('categorie') then begin %>  <a href="admin/categorie">Categorie</a><% end; %>
<% if Utente.Puo('utenti') then begin %>  <a href="admin/utenti">Utenti</a><% end; %>
<% if Utente.Puo('registro') then begin %>  <a href="admin/registro">Registro</a><% end; %>
<% if Utente.Puo('logger') then begin %>  <a href="admin/logger">Logger</a><% end; %>
<% if Utente.Puo('errori') then begin %>  <a href="admin/errori">Errori</a><% end; %>
<% if Utente.Puo('stato') then begin %>  <a href="admin/stato">Stato</a><% end; %>
<% if Utente.Puo('lavori') then begin %>  <a href="admin/lavori">Lavori</a><% end; %>
  <span class="chi"><a href="admin/profilo"><%= Html(Utente.Nome) %></a> · <%= Html(Utente.Ruolo) %></span>
  <form method="post" action="admin/esci"><% CampoToken; %><button>Esci</button></form>
</nav>
