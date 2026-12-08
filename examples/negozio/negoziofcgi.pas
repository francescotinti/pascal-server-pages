program negoziofcgi;

{ Lo stesso negozio servito in FastCGI (dietro nginx, vedi deploy/nginx.conf): è pspfcgi con le
  registrazioni davanti. }

{$mode objfpc}{$H+}

uses
  {$ifdef unix}{$ifndef PSP_HEAPTRC}cmem,{$endif} cthreads,{$endif}
  pspmemlimit, pspfcgimain, carrello;

begin
  RegistraNegozio;
  PspRunFcgiServer('negoziofcgi');
end.
