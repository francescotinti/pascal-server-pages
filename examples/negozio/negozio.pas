program negozio;

{ Esempio: un server di pagine con due oggetti propri. È pspd con due righe in più.

      ./build.sh
      ~/.cache/psp/build/main/negozio --root=examples/negozio/www --port=8080 --dev }

{$mode objfpc}{$H+}

uses
  {$ifdef unix}{$ifndef PSP_HEAPTRC}cmem,{$endif} cthreads,{$endif}
  pspmemlimit, pspdmain, pspbean, carrello;

begin
  { un Carrello nuovo per ogni pagina; un solo Listino per tutto il server }
  PspBeans.Add('Carrello', TCarrello, TypeInfo(ICarrello));
  PspBeans.AddShared('Listino', TListino.Create, TypeInfo(IListino));
  PspRunHttpServer('negozio');
end.
