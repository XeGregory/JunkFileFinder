unit UJunkFileFinder;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants,
  System.Classes, Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs,
  Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.CheckLst, JunkFileFinder.Core;

type
  TFJunkFileFinder = class(TForm)
    ListPaths: TCheckListBox;
    ListResults: TListView;
    Status: TGroupBox;
    Progress: TProgressBar;
    PanelBtn: TPanel;
    ActStartScan: TButton;
    ActClear: TButton;

    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure ActStartScanClick(Sender: TObject);
    procedure ActClearClick(Sender: TObject);

  private { Déclarations privées }
    FJunkFileFinder: TJunkFileFinder;
    procedure OnScanProgress(const CurrentPath: string;
      DirIndex, DirCount, ItemsInDir, ItemsProcessed: Integer);
    procedure OnScanFinished(Success: Boolean; const MessageText: string);
  end;

var
  FJunkFileFinder: TFJunkFileFinder;

implementation

{$R *.dfm}

procedure TFJunkFileFinder.OnScanProgress(const CurrentPath: string;
  DirIndex, DirCount, ItemsInDir, ItemsProcessed: Integer);
begin
  if ItemsInDir > 0 then
    Status.Caption := Format('Scan: %s  (%d/%d) Fichiers: %d/%d',
      [CurrentPath, DirIndex, DirCount, ItemsProcessed, ItemsInDir])
  else
    Status.Caption := Format('Scan: %s  (%d/%d)',
      [CurrentPath, DirIndex, DirCount]);

  Status.Refresh;
end;

procedure TFJunkFileFinder.OnScanFinished(Success: Boolean;
  const MessageText: string);
begin
  Status.Caption := MessageText;
  ActStartScan.Enabled := True;
  ActClear.Enabled := True;
  Progress.Position := 0;
end;

procedure TFJunkFileFinder.FormCreate(Sender: TObject);
begin
  FJunkFileFinder := TJunkFileFinder.Create(ListResults, ListPaths, Progress);

  FJunkFileFinder.OnProgress := OnScanProgress;
  FJunkFileFinder.OnFinished := OnScanFinished;

  ListResults.ViewStyle := vsReport;
  ListResults.GroupView := True;

  Progress.Position := 0;
  Progress.Max := 100;
  Status.Caption := 'Prét';
end;

procedure TFJunkFileFinder.FormDestroy(Sender: TObject);
begin
  if Assigned(FJunkFileFinder) then
    FJunkFileFinder.Free;
end;

procedure TFJunkFileFinder.ActStartScanClick(Sender: TObject);
begin
  if Assigned(FJunkFileFinder) then
  begin
    ActStartScan.Enabled := False;
    ActClear.Enabled := False;
    FJunkFileFinder.ClearList;
    FJunkFileFinder.StartScan;
  end;
end;

procedure TFJunkFileFinder.ActClearClick(Sender: TObject);
begin
  if Assigned(FJunkFileFinder) then
  begin
    Progress.Position := 0;
    FJunkFileFinder.ClearList;
    Status.Caption := 'Prét';
  end;
end;

end.
