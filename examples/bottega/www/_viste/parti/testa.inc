<!DOCTYPE html>
<html lang="it">
<head>
<meta charset="utf-8">
<base href="/">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><%= H(Sito.Titolo) %> — Bottega</title>
<link rel="stylesheet" href="stile.css">
<% if Sito.Canonico <> '' then Write('<link rel="canonical" href="' + H(Sito.Canonico) + '">'); %>
</head>
<body>
<header class="testata">
  <a class="marchio" href="/">Bottega</a>
  <nav>
<%! var TestaI: Integer; %>
<% for TestaI := 0 to Sito.Categorie - 1 do begin %>
    <a href="categoria/<%= Server.URLEncode(Sito.Categoria(TestaI).Slug) %>"><%= H(Sito.Categoria(TestaI).Nome) %></a>
<% end; %>
  </nav>
  <div class="conti">
    <a href="carrello">Carrello (<span id="pezzi"><%= Sito.CarrelloPezzi %></span>)</a>
  </div>
</header>
<main>
<% if Sito.Avviso <> '' then begin %><p class="avviso" role="status"><%= H(Sito.Avviso) %></p><% end; %>
