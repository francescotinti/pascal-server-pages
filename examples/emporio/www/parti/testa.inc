<% CaricaCategorie; LeggiCarrello; LeggiDesideri; %><!DOCTYPE html>
<html lang="it">
<head>
<meta charset="utf-8">
<base href="/">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><%= H(Titolo) %> — Emporio</title>
<link rel="stylesheet" href="stile.css">
<% if Canonico <> '' then Write('<link rel="canonical" href="' + H(Canonico) + '">'); %>
</head>
<body>
<header class="testata">
  <a class="marchio" href="index.psp">Emporio</a>
  <nav>
<%! var TestaI: Integer; %>
<% for TestaI := 0 to CatN - 1 do begin %>
    <a href="categoria/<%= Server.URLEncode(CatSlug[TestaI]) %>"><%= H(CatNome[TestaI]) %></a>
<% end; %>
  </nav>
  <div class="conti">
    <a href="desideri.psp">♡ Desideri (<%= DesN %>)</a>
    <a href="carrello.psp">Carrello (<%= CarrelloPezzi %>)</a>
  </div>
</header>
<main>
