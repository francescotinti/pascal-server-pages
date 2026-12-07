<%!
{ Intestazione comune: ogni pagina imposta Titolo prima di includerla. }
var
  Titolo: string;
%><!DOCTYPE html>
<html lang="it">
<head>
  <meta charset="utf-8">
  <link rel="stylesheet" href="/stile.css">
  <title><%= Server.HTMLEncode(Titolo) %></title>
</head>
<body>
  <nav><a href="/">Inizio</a> · <a href="/saluto.psp">Form e sessione</a> · <a href="/contatore.psp">Contatore</a> · <a href="/carica.psp">Caricare un file</a> · <a href="/messaggi.psp">Messaggi</a></nav>
  <h1><%= Server.HTMLEncode(Titolo) %></h1>
