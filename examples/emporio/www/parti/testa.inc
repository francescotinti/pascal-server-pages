<% CaricaCategorie; LeggiCarrello; LeggiDesideri; %><!DOCTYPE html>
<html lang="it">
<head>
<meta charset="utf-8">
<base href="/">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><%= Html(Titolo) %> — Emporio</title>
<link rel="stylesheet" href="stile.css">
<% { l'indirizzo ufficiale della pagina: assoluto, se il server sa come si chiama il sito da fuori }
   if Canonico <> '' then Write('<link rel="canonical" href="' + Html(Server.PublicUrl + Canonico) + '">'); %>
</head>
<body>
<header class="testata">
  <a class="marchio" href="index.psp">Emporio</a>
  <nav>
<%! var IndiceTestata: Integer; %>
<% for IndiceTestata := 0 to NumeroCategorie - 1 do begin %>
    <a href="categoria/<%= Server.URLEncode(SlugCategorie[IndiceTestata]) %>"><%= Html(NomiCategorie[IndiceTestata]) %></a>
<% end; %>
  </nav>
  <div class="conti">
    <a href="desideri.psp">♡ Desideri (<%= VociDesideri %>)</a>
    <a href="carrello.psp">Carrello (<%= CarrelloPezzi %>)</a>
  </div>
</header>
<main>
