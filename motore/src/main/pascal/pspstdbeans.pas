{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.
  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }
unit pspstdbeans;

interface

implementation

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, pspbean, pspform, psptable;

type
  TPspForm_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TPspForm_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TPspForm_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' value error errorcode caption haslabel clean errorfield errorline input inputas textarea select checkbox hidden errorbox errorcount ') >= 0;
end;

function TPspForm_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TPspForm;
begin
  Result := PspNone();
  Target := TPspForm(Bean);
  case Member of
    'value':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.Value');
        PspBeanNeedCount(Args, 1, 'TPspForm.Value');
        Result := PspText(Target.Value(PspBeanText(Args, 0, 'TPspForm.Value')));
      end;
    'error':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.Error');
        PspBeanNeedCount(Args, 1, 'TPspForm.Error');
        Result := PspText(Target.Error(PspBeanText(Args, 0, 'TPspForm.Error')));
      end;
    'errorcode':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.ErrorCode');
        PspBeanNeedCount(Args, 1, 'TPspForm.ErrorCode');
        Result := PspText(Target.ErrorCode(PspBeanText(Args, 0, 'TPspForm.ErrorCode')));
      end;
    'caption':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.Caption');
        PspBeanNeedCount(Args, 1, 'TPspForm.Caption');
        Result := PspText(Target.Caption(PspBeanText(Args, 0, 'TPspForm.Caption')));
      end;
    'haslabel':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.HasLabel');
        PspBeanNeedCount(Args, 1, 'TPspForm.HasLabel');
        Result := PspBoolean(Target.HasLabel(PspBeanText(Args, 0, 'TPspForm.HasLabel')));
      end;
    'clean':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.Clean');
        PspBeanNeedCount(Args, 1, 'TPspForm.Clean');
        Result := PspText(Target.Clean(PspBeanText(Args, 0, 'TPspForm.Clean')));
      end;
    'errorfield':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.ErrorField');
        PspBeanNeedCount(Args, 1, 'TPspForm.ErrorField');
        Result := PspText(Target.ErrorField(Int(PspBeanInteger(Args, 0, 'TPspForm.ErrorField'))));
      end;
    'errorline':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.ErrorLine');
        PspBeanNeedCount(Args, 1, 'TPspForm.ErrorLine');
        Result := PspText(Target.ErrorLine(Int(PspBeanInteger(Args, 0, 'TPspForm.ErrorLine'))));
      end;
    'input':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.Input');
        PspBeanNeedCount(Args, 1, 'TPspForm.Input');
        Result := PspText(Target.Input(PspBeanText(Args, 0, 'TPspForm.Input')));
      end;
    'inputas':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.InputAs');
        PspBeanNeedCount(Args, 2, 'TPspForm.InputAs');
        Result := PspText(Target.InputAs(PspBeanText(Args, 0, 'TPspForm.InputAs'), PspBeanText(Args, 1, 'TPspForm.InputAs')));
      end;
    'textarea':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.TextArea');
        PspBeanNeedCount(Args, 2, 'TPspForm.TextArea');
        Result := PspText(Target.TextArea(PspBeanText(Args, 0, 'TPspForm.TextArea'), Int(PspBeanInteger(Args, 1, 'TPspForm.TextArea'))));
      end;
    'select':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.Select');
        PspBeanNeedCount(Args, 1, 'TPspForm.Select');
        Result := PspText(Target.Select(PspBeanText(Args, 0, 'TPspForm.Select')));
      end;
    'checkbox':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.Checkbox');
        PspBeanNeedCount(Args, 1, 'TPspForm.Checkbox');
        Result := PspText(Target.Checkbox(PspBeanText(Args, 0, 'TPspForm.Checkbox')));
      end;
    'hidden':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.Hidden');
        PspBeanNeedCount(Args, 1, 'TPspForm.Hidden');
        Result := PspText(Target.Hidden(PspBeanText(Args, 0, 'TPspForm.Hidden')));
      end;
    'errorbox':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.ErrorBox');
        PspBeanNeedCount(Args, 0, 'TPspForm.ErrorBox');
        Result := PspText(Target.ErrorBox());
      end;
    'errorcount':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspForm.ErrorCount');
        PspBeanNeedCount(Args, 0, 'TPspForm.ErrorCount');
        Result := PspInteger(Int64(Target.ErrorCount));
      end;
  else
    PspBeanNoMember('TPspForm', Member);
  end;
end;

function TPspForm_Class.TypeName: string;
begin
  Result := 'TPspForm';
end;

function TPspForm_Class.NewBean: TPspBean;
begin
  Result := TPspForm.Create();
end;

function TPspForm_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TPspForm_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TPspForm';
end;

function TPspForm_Class.Declarations: string;
begin
  Result := ''
    + 'function Value(Field: string): string;' + #10
    + 'function Error(Field: string): string;' + #10
    + 'function ErrorCode(Field: string): string;' + #10
    + 'function Caption(Field: string): string;' + #10
    + 'function HasLabel(Field: string): Boolean;' + #10
    + 'function Clean(Field: string): string;' + #10
    + 'function ErrorField(Number: Int): string;' + #10
    + 'function ErrorLine(Number: Int): string;' + #10
    + 'function Input(Field: string): string;' + #10
    + 'function InputAs(Field: string; InputType: string): string;' + #10
    + 'function TextArea(Field: string; RowCount: Int): string;' + #10
    + 'function Select(Field: string): string;' + #10
    + 'function Checkbox(Field: string): string;' + #10
    + 'function Hidden(Field: string): string;' + #10
    + 'function ErrorBox: string;' + #10
    + 'property ErrorCount: Int read;' + #10
    ;
end;

type
  TPspTable_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TPspTable_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TPspTable_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' render pager cell rowcount total page pages caption cssclass emptytext ') >= 0;
end;

function TPspTable_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TPspTable;
begin
  Result := PspNone();
  Target := TPspTable(Bean);
  case Member of
    'render':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspTable.Render');
        PspBeanNeedCount(Args, 0, 'TPspTable.Render');
        Result := PspText(Target.Render());
      end;
    'pager':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspTable.Pager');
        PspBeanNeedCount(Args, 0, 'TPspTable.Pager');
        Result := PspText(Target.Pager());
      end;
    'cell':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspTable.Cell');
        PspBeanNeedCount(Args, 2, 'TPspTable.Cell');
        Result := PspText(Target.Cell(Int(PspBeanInteger(Args, 0, 'TPspTable.Cell')), PspBeanText(Args, 1, 'TPspTable.Cell')));
      end;
    'rowcount':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspTable.RowCount');
        PspBeanNeedCount(Args, 0, 'TPspTable.RowCount');
        Result := PspInteger(Int64(Target.RowCount));
      end;
    'total':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPspTable.Total');
        Target.Total := Int(PspBeanInteger(Args, 0, 'TPspTable.Total'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPspTable.Total');
        Result := PspInteger(Int64(Target.Total));
      end;
    'page':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspTable.Page');
        PspBeanNeedCount(Args, 0, 'TPspTable.Page');
        Result := PspInteger(Int64(Target.Page));
      end;
    'pages':
      begin
        PspBeanReadOnly(IsAssignment, 'TPspTable.Pages');
        PspBeanNeedCount(Args, 0, 'TPspTable.Pages');
        Result := PspInteger(Int64(Target.Pages));
      end;
    'caption':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPspTable.Caption');
        Target.Caption := PspBeanText(Args, 0, 'TPspTable.Caption');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPspTable.Caption');
        Result := PspText(Target.Caption);
      end;
    'cssclass':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPspTable.CssClass');
        Target.CssClass := PspBeanText(Args, 0, 'TPspTable.CssClass');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPspTable.CssClass');
        Result := PspText(Target.CssClass);
      end;
    'emptytext':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPspTable.EmptyText');
        Target.EmptyText := PspBeanText(Args, 0, 'TPspTable.EmptyText');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPspTable.EmptyText');
        Result := PspText(Target.EmptyText);
      end;
  else
    PspBeanNoMember('TPspTable', Member);
  end;
end;

function TPspTable_Class.TypeName: string;
begin
  Result := 'TPspTable';
end;

function TPspTable_Class.NewBean: TPspBean;
begin
  Result := TPspTable.Create();
end;

function TPspTable_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TPspTable_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TPspTable';
end;

function TPspTable_Class.Declarations: string;
begin
  Result := ''
    + 'function Render: string;' + #10
    + 'function Pager: string;' + #10
    + 'function Cell(Row: Int; Column: string): string;' + #10
    + 'property RowCount: Int read;' + #10
    + 'property Total: Int read write;' + #10
    + 'property Page: Int read;' + #10
    + 'property Pages: Int read;' + #10
    + 'property Caption: string read write;' + #10
    + 'property CssClass: string read write;' + #10
    + 'property EmptyText: string read write;' + #10
    ;
end;

initialization
  PspBeans().Provide(TPspForm_Class.Create());
  PspBeans().Provide(TPspTable_Class.Create());

end.
