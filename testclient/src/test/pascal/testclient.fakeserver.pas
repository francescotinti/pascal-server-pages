(* An HTTP server for the tests: a thread of this program that accepts one connection at a time,
   keeps the request it received and answers with the text it was told to. *)
unit testclient.fakeserver;

interface

uses
  SysUtils, StrUtils, Classes, Generics.Collections, Net.Sockets;

type
  TFakeHttp = class(TThread)
  private
    function ReadRequest(Handle: Int): string;
  protected
    procedure Execute; override;
  public
    Listener: Int;
    Port: UInt16;
    { What it answers, the whole text of the response: set before the client connects. }
    Answer: string;
    { Every request it saw, as it came. }
    Requests: TList<string>;
    constructor Create;
    procedure Finish;
    function Last: string;
  end;

implementation

constructor TFakeHttp.Create;
begin
  inherited Create(True);
  Answer := 'HTTP/1.1 200 OK' + #13#10 + 'Content-Length: 2' + #13#10#13#10 + 'ok';
  Requests := TList<string>.Create();
  Listener := TcpListenEphemeral(INADDR_LOOPBACK, 8, Port);
end;

procedure TFakeHttp.Finish;
begin
  { wakes the accept }
  Shutdown(Listener, SHUT_RDWR);
  inherited WaitFor();
  CloseSocket(Listener);
end;

function TFakeHttp.Last: string;
begin
  Result := '';
  if Requests.Count > 0 then
    Result := Requests[Requests.Count - 1];
end;

function TFakeHttp.ReadRequest(Handle: Int): string;
var
  Piece, Lower: string;
  HeadEnd, LengthAt, LineEnd, Wanted: Int;
begin
  Result := '';
  while True do
  begin
    HeadEnd := Pos(#13#10#13#10, Result);
    if HeadEnd >= 0 then
    begin
      Wanted := 0;
      Lower := LowerCase(Copy(Result, 0, HeadEnd + 2));
      LengthAt := Pos('content-length:', Lower);
      if LengthAt >= 0 then
      begin
        LineEnd := LengthAt;
        while Lower[LineEnd] <> 13 do
          LineEnd := LineEnd + 1;
        Wanted := StrToIntDef(Trim(Copy(Lower, LengthAt + 15, LineEnd - LengthAt - 15)), 0);
      end;
      if Length(Result) >= HeadEnd + 4 + Wanted then
        Exit;
    end;
    if WaitFd(Handle, False, 3000) <> 1 then
      Exit;
    Piece := RecvString(Handle, 65536);
    if Piece = '' then
      Exit;
    Result := Result + Piece;
  end;
end;

procedure TFakeHttp.Execute;
var
  Handle: Int;
begin
  while True do
  begin
    Handle := AcceptConn(Listener);
    if Handle < 0 then
      Exit;
    Requests.Add(Self.ReadRequest(Handle));
    SendAll(Handle, Answer);
    Net.Sockets.Close(Handle);
  end;
end;

end.
