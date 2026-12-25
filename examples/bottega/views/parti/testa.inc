<!DOCTYPE html>
<html lang="it">
<head>
<meta charset="utf-8">
<base href="/">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><%= Html(Sito.Titolo) %> — Bottega</title>
<link rel="stylesheet" href="<%= Server.Asset('stile.css') %>">
<% { l'indirizzo ufficiale della pagina: assoluto, se il server sa come si chiama il sito da fuori }
   if Sito.Canonico <> '' then Write('<link rel="canonical" href="' + Html(Server.PublicUrl + Sito.Canonico) + '">'); %>
</head>
<body>
<header class="testata">
  <a class="marchio" href="/">Bottega</a>
  <nav>
<%! var IndiceCategoria: Integer; %>
<% for IndiceCategoria := 0 to Sito.Categorie - 1 do begin %>
    <a href="categoria/<%= Server.URLEncode(Sito.Categoria(IndiceCategoria).Slug) %>"><%= Html(Sito.Categoria(IndiceCategoria).Nome) %></a>
<% end; %>
  </nav>
  <div class="conti">
    <a href="carrello">Carrello (<span id="pezzi"><%= Sito.CarrelloPezzi %></span>)</a>
  </div>
</header>
<main>
<% if Sito.Avviso <> '' then begin %><p class="avviso" role="status"><%= Html(Sito.Avviso) %></p><% end; %>
