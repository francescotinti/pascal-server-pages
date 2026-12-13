<!DOCTYPE html>
<html lang="it">
<head>
<meta charset="utf-8">
<base href="/">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><%= Html(Pagina.Titolo) %> — Scheletro</title>
<link rel="stylesheet" href="stile.css">
</head>
<body>
<header><a href="/">Appunti</a></header>
<main>
<% if Pagina.Avviso <> '' then begin %><p class="avviso" role="status"><%= Html(Pagina.Avviso) %></p><% end; %>
