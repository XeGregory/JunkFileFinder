unit JunkFileFinder.Core;

interface

uses
  System.Classes, System.SysUtils, System.Generics.Collections, Vcl.ComCtrls,
  Vcl.CheckLst, Vcl.Controls, IOUtils, System.Types;

type
  TOnScanProgress = reference to procedure(const CurrentPath: string;
    DirIndex, DirCount, ItemsInDir, ItemsProcessed: Integer);
  TOnScanFinished = reference to procedure(Success: Boolean;
    const MessageText: string);

  TJunkFileFinder = class
  private
    FResultsList: TListView;
    FPathsCheckListBox: TCheckListBox;
    FProgressBar: TProgressBar;
    FFoundFiles: TStringList;

    FScanPathMap: TList<string>;
    FDefaultTitles: TArray<string>;
    FDefaultScanPaths: TArray<string>;

    FOnProgress: TOnScanProgress;
    FOnFinished: TOnScanFinished;

    procedure DoSetProgress(const APath: string; DirIndex, DirCount, ItemsInDir,
      ItemsProcessed: Integer);
    procedure DoFinish(Success: Boolean; const Msg: string);

    procedure InternalStartScan(const PathsToScan: TArray<string>);
    function ExpandUserPaths(const PathTemplate: string): TArray<string>;
    procedure EnsureCheckListInitialized;

    function GetFileSizeSafe(const APath: string): Int64;
    function FormatBytes(ABytes: Int64): string;

    procedure PopulateResultsListView(const ResultsMap
      : TDictionary<Integer, TStringList>; const TotalFiles: Int64;
      const TotalBytes: Int64);

    function ScanForPartialFiles(var TotalFilesFound: Int64;
      var TotalBytes: Int64): TStringList;
  public
    constructor Create(AResultsList: TListView;
      APathsCheckListBox: TCheckListBox; AProgressBar: TProgressBar);
    destructor Destroy; override;

    procedure StartScan;
    procedure ClearList;

    property OnProgress: TOnScanProgress read FOnProgress write FOnProgress;
    property OnFinished: TOnScanFinished read FOnFinished write FOnFinished;
  end;

implementation

type
  TPathEntry = record
    Path: string;
    TitleIndex: Integer;
  end;

  TPathEntryList = TList<TPathEntry>;

constructor TJunkFileFinder.Create(AResultsList: TListView;
  APathsCheckListBox: TCheckListBox; AProgressBar: TProgressBar);
begin
  inherited Create;
  FResultsList := AResultsList;
  FPathsCheckListBox := APathsCheckListBox;
  FProgressBar := AProgressBar;

  FFoundFiles := TStringList.Create;
  FFoundFiles.Duplicates := dupIgnore;
  FFoundFiles.Sorted := False;

  FScanPathMap := TList<string>.Create;

  // Titres lisibles (avec Cache Firefox groupé en une seule entrée)
  FDefaultTitles := ['Fichiers temporaires système',
    'Fichiers temporaires utilisateur', 'Mises à jour - Download', 'Prefetch',
    'Corbeille (tous volumes)', 'Ancienne installation Windows',
    'Cache Internet/Edge', 'Temp UWP / Packages', 'Cache Google Chrome',
    'Cache Microsoft Edge', 'Journaux Windows', 'WER ReportArchive',
    'DriverStore FileRepository', 'ProgramData Temp',
    'AppData Roaming (caches)', 'Windows Panther',
    'Téléchargements utilisateur', 'Thumbnail Cache (thumbcache_*.db)',
    'Windows Installer', 'Cache Firefox (tous profils)'];

  // Modèles de chemins (Cache Firefox groupé en une seule entrée séparée par '|')
  FDefaultScanPaths := ['C:\Windows\Temp', '%TEMP%',
    'C:\Windows\SoftwareDistribution\Download', 'C:\Windows\Prefetch',
    'C:\$Recycle.Bin', 'C:\Windows.old',
    'C:\Users\%USERNAME%\AppData\Local\Microsoft\Windows\INetCache',
    'C:\Users\%USERNAME%\AppData\Local\Packages\*\LocalState\Temp',
    'C:\Users\%USERNAME%\AppData\Local\Google\Chrome\User Data\Default\Cache',
    'C:\Users\%USERNAME%\AppData\Local\Microsoft\Edge\User Data\Default\Cache',
    'C:\Windows\Logs', 'C:\ProgramData\Microsoft\Windows\WER\ReportArchive',
    'C:\Windows\System32\DriverStore\FileRepository', 'C:\ProgramData\Temp',
    'C:\Users\%USERNAME%\AppData\Roaming', 'C:\Windows\Panther',
    'C:\Users\%USERNAME%\Downloads',
    'C:\Users\%USERNAME%\AppData\Local\Microsoft\Windows\Explorer',
  // thumbcache_*.db
  'C:\Windows\Installer',
    '%APPDATA%\Mozilla\Firefox\Profiles\*\cache2|%LOCALAPPDATA%\Mozilla\Firefox\Profiles\*\cache2'];

  EnsureCheckListInitialized;
end;

destructor TJunkFileFinder.Destroy;
begin
  FScanPathMap.Free;
  FFoundFiles.Free;
  inherited;
end;

procedure TJunkFileFinder.EnsureCheckListInitialized;
var
  I: Integer;
  PathTemplate: string;
  ResolvedPath: string;
begin
  if not Assigned(FPathsCheckListBox) then
    Exit;

  if FPathsCheckListBox.Items.Count = 0 then
  begin
    if Length(FDefaultTitles) <> Length(FDefaultScanPaths) then
      Exit;

    FPathsCheckListBox.Items.BeginUpdate;
    try
      for I := Low(FDefaultScanPaths) to High(FDefaultScanPaths) do
      begin
        PathTemplate := FDefaultScanPaths[I];
        // Pour l'affichage, remplacer les variables courantes par leurs valeurs
        ResolvedPath := PathTemplate.Replace('%USERNAME%',
          GetEnvironmentVariable('USERNAME'), [rfIgnoreCase]);
        ResolvedPath := ResolvedPath.Replace('%TEMP%',
          GetEnvironmentVariable('TEMP'), [rfIgnoreCase]);
        ResolvedPath := ResolvedPath.Replace('%USERPROFILE%',
          GetEnvironmentVariable('USERPROFILE'), [rfIgnoreCase]);
        ResolvedPath := ResolvedPath.Replace('%APPDATA%',
          GetEnvironmentVariable('APPDATA'), [rfIgnoreCase]);
        ResolvedPath := ResolvedPath.Replace('%LOCALAPPDATA%',
          GetEnvironmentVariable('LOCALAPPDATA'), [rfIgnoreCase]);

        // Si le modèle contient plusieurs sous-modèles séparés par '|', afficher la première partie résolue pour lisibilité
        if ResolvedPath.Contains('|') then
          ResolvedPath := ResolvedPath.Substring(0, ResolvedPath.IndexOf('|'));

        FPathsCheckListBox.Items.Add(FDefaultTitles[I]);
        FPathsCheckListBox.Checked[FPathsCheckListBox.Items.Count - 1] := True;

        // Stocker le template tel quel (avec '|' si présent)
        FScanPathMap.Add(PathTemplate);
      end;
    finally
      FPathsCheckListBox.Items.EndUpdate;
    end;
  end
  else
  begin
    FScanPathMap.Clear;
    for I := 0 to FPathsCheckListBox.Items.Count - 1 do
    begin
      if FPathsCheckListBox.Items[I].Contains(' — ') then
        ResolvedPath := FPathsCheckListBox.Items[I]
          .Substring(FPathsCheckListBox.Items[I].IndexOf(' — ') + 3)
      else
        ResolvedPath := FPathsCheckListBox.Items[I];
      FScanPathMap.Add(ResolvedPath);
    end;
  end;
end;

procedure TJunkFileFinder.DoSetProgress(const APath: string;
  DirIndex, DirCount, ItemsInDir, ItemsProcessed: Integer);
begin
  if Assigned(FOnProgress) then
    FOnProgress(APath, DirIndex, DirCount, ItemsInDir, ItemsProcessed);

  if Assigned(FProgressBar) then
  begin
    if ItemsInDir > 0 then
    begin
      FProgressBar.Max := ItemsInDir;
      FProgressBar.Position := ItemsProcessed;
    end
    else
    begin
      FProgressBar.Max := 100;
      FProgressBar.Position := 0;
    end;
  end;
end;

procedure TJunkFileFinder.DoFinish(Success: Boolean; const Msg: string);
begin
  if Assigned(FOnFinished) then
    FOnFinished(Success, Msg);

  if Assigned(FProgressBar) then
    FProgressBar.Position := FProgressBar.Max;
end;

function TJunkFileFinder.GetFileSizeSafe(const APath: string): Int64;
var
  Fs: TFileStream;
begin
  Result := 0;
  if (APath = '') or not FileExists(APath) then
    Exit;
  try
    Fs := TFileStream.Create(APath, fmOpenRead or fmShareDenyNone);
    try
      Result := Fs.Size;
    finally
      Fs.Free;
    end;
  except
    Result := 0;
  end;
end;

function TJunkFileFinder.FormatBytes(ABytes: Int64): string;
const
  KB = 1024;
  MB = KB * 1024;
  GB = MB * 1024;
begin
  if ABytes >= GB then
    Result := FormatFloat('0.00', ABytes / GB) + ' Go'
  else if ABytes >= MB then
    Result := FormatFloat('0.00', ABytes / MB) + ' Mo'
  else if ABytes >= KB then
    Result := FormatFloat('0.00', ABytes / KB) + ' Ko'
  else
    Result := Format('%d octets', [ABytes]);
end;

function TJunkFileFinder.ExpandUserPaths(const PathTemplate: string)
  : TArray<string>;
var
  S, UserName, TempEnv, UserProfile, AppData, LocalAppData: string;
  Parts: TArray<string>;
  Part: string;
  PartResults: TArray<string>;
  I, J: Integer;
  BaseDir: string;
  FoundDirs: TArray<string>;
  DirName: string;
  Results: TList<string>;
begin
  Results := TList<string>.Create;
  try
    // Si plusieurs sous-modèles séparés par '|' sont fournis, traiter chacun séparément
    if PathTemplate.Contains('|') then
    begin
      Parts := PathTemplate.Split(['|']);
      for I := Low(Parts) to High(Parts) do
      begin
        Part := Parts[I].Trim;
        PartResults := ExpandUserPaths(Part);
        // recursion: chaque part ne contiendra pas '|'
        for J := Low(PartResults) to High(PartResults) do
          Results.Add(PartResults[J]);
      end;
      Result := Results.ToArray;
      Exit;
    end;

    // Remplacements d'environnement
    S := PathTemplate;
    UserName := GetEnvironmentVariable('USERNAME');
    UserProfile := GetEnvironmentVariable('USERPROFILE');
    AppData := GetEnvironmentVariable('APPDATA');
    LocalAppData := GetEnvironmentVariable('LOCALAPPDATA');
    TempEnv := GetEnvironmentVariable('TEMP');

    S := S.Replace('%USERNAME%', UserName, [rfIgnoreCase]);
    S := S.Replace('%USERPROFILE%', UserProfile, [rfIgnoreCase]);
    S := S.Replace('%APPDATA%', AppData, [rfIgnoreCase]);
    S := S.Replace('%LOCALAPPDATA%', LocalAppData, [rfIgnoreCase]);
    S := S.Replace('%TEMP%', TempEnv, [rfIgnoreCase]);

    // Gérer wildcard '*' dans un segment de dossier
    if S.Contains('*') then
    begin
      BaseDir := S;
      while (BaseDir <> '') and (BaseDir[Length(BaseDir)] <> '\') and
        (BaseDir[Length(BaseDir)] <> '/') do
        BaseDir := TPath.GetDirectoryName(BaseDir);
      if BaseDir = '' then
        BaseDir := ExtractFilePath(S);

      if DirectoryExists(BaseDir) then
      begin
        FoundDirs := TDirectory.GetDirectories(BaseDir);
        for I := 0 to Length(FoundDirs) - 1 do
        begin
          DirName := ExtractFileName(FoundDirs[I]);
          Results.Add(S.Replace('*', DirName, [rfReplaceAll]));
        end;
      end;
    end
    else
      Results.Add(S);

    Result := Results.ToArray;
  finally
    Results.Free;
  end;
end;

function TJunkFileFinder.ScanForPartialFiles(var TotalFilesFound: Int64;
  var TotalBytes: Int64): TStringList;
var
  Patterns: TArray<string>;
  I: Integer;
  Found: TArray<string>;
  K: Integer;
  UserProfile: string;
  FileName: string;
begin
  Result := TStringList.Create;
  Patterns := TArray<string>.Create('*.crdownload', '*.part', '*.partial',
    '*.download');

  UserProfile := GetEnvironmentVariable('USERPROFILE');
  for I := Low(Patterns) to High(Patterns) do
  begin
    try
      Found := TDirectory.GetFiles(UserProfile, Patterns[I],
        TSearchOption.soAllDirectories);
    except
      Found := [];
    end;

    for K := 0 to High(Found) do
    begin
      FileName := ExtractFileName(Found[K]);
      if SameText(FileName, 'desktop.ini') then
        Continue;

      if FFoundFiles.IndexOf(Found[K]) = -1 then
      begin
        FFoundFiles.Add(Found[K]);
        Inc(TotalFilesFound);
        Inc(TotalBytes, GetFileSizeSafe(Found[K]));
      end;

      Result.Add(Found[K]);
    end;
  end;
end;

function GetFileLastAccessTimeSafe(const APath: string): TDateTime;
begin
  Result := 0;
  if (APath = '') or not FileExists(APath) then
    Exit;
  try
    Result := TFile.GetLastAccessTime(APath);
  except
    Result := 0;
  end;
end;

function GetFileLastWriteTimeSafe(const APath: string): TDateTime;
begin
  Result := 0;
  if (APath = '') or not FileExists(APath) then
    Exit;
  try
    Result := TFile.GetLastWriteTime(APath);
  except
    Result := 0;
  end;
end;

procedure TJunkFileFinder.PopulateResultsListView(const ResultsMap
  : TDictionary<Integer, TStringList>; const TotalFiles: Int64;
  const TotalBytes: Int64);
var
  TitleIdx: Integer;
  Grp: TListGroup;
  List: TStringList;
  I: Integer;
  Item: TListItem;
  PartialList: TStringList;
  FileSize: Int64;
  LastWrite, lastAccess: TDateTime;
  sLastWrite, sLastAccess: string;
  HeaderItem: TListItem;
begin
  if not Assigned(FResultsList) then
    Exit;

  if FResultsList.Columns.Count < 5 then
  begin
    FResultsList.Columns.BeginUpdate;
    try
      FResultsList.Columns.Clear;
      FResultsList.Columns.Add.Caption := 'Nom';
      FResultsList.Columns.Add.Caption := 'Chemin complet';
      FResultsList.Columns.Add.Caption := 'Taille';
      FResultsList.Columns.Add.Caption := 'Modifié';
      FResultsList.Columns.Add.Caption := 'Dernier accès';
      FResultsList.Columns[0].Width := 250;
      FResultsList.Columns[1].Width := 450;
      FResultsList.Columns[2].Width := 100;
      FResultsList.Columns[3].Width := 200;
      FResultsList.Columns[4].Width := 200;
    finally
      FResultsList.Columns.EndUpdate;
    end;
  end;

  FResultsList.Items.BeginUpdate;
  try
    FResultsList.Items.Clear;
    FResultsList.Groups.Clear;

    // Résumé en tête (groupe)
    Grp := FResultsList.Groups.Add;
    Grp.Header := Format('JunkFileFinder — Résultats : %d fichiers, total %s',
      [TotalFiles, FormatBytes(TotalBytes)]);
    Grp.GroupID := 0;

    // Créer un groupe par titre et y ajouter les fichiers
    for TitleIdx := 0 to High(FDefaultTitles) do
    begin
      if ResultsMap.TryGetValue(TitleIdx, List) then
      begin
        if List.Count = 0 then
          Continue;

        Grp := FResultsList.Groups.Add;
        Grp.State := [lgsCollapsed, lgsCollapsible];
        Grp.Header := Format('%s (%d fichiers)', [FDefaultTitles[TitleIdx],
          List.Count]);
        Grp.GroupID := Grp.Index;

        // --- Ligne d'en-tête interne au groupe ---
        HeaderItem := FResultsList.Items.Add;
        HeaderItem.Caption := '# Nom';
        HeaderItem.SubItems.Add('# Chemin complet');
        HeaderItem.SubItems.Add('# Taille');
        HeaderItem.SubItems.Add('# Modifié');
        HeaderItem.SubItems.Add('# Dernier accès');
        HeaderItem.GroupID := Grp.GroupID;
        HeaderItem.Data := Pointer(-1); // marqueur "en-tête"

        // Ajouter les fichiers du groupe
        for I := 0 to List.Count - 1 do
        begin
          if SameText(ExtractFileName(List[I]), 'desktop.ini') then
            Continue;

          Item := FResultsList.Items.Add;
          Item.Caption := ExtractFileName(List[I]); // Nom
          Item.SubItems.Add(List[I]); // Chemin complet

          // Taille
          FileSize := GetFileSizeSafe(List[I]);
          Item.SubItems.Add(FormatBytes(FileSize)); // Colonne Taille

          // Date de modification (Modifié)
          LastWrite := GetFileLastWriteTimeSafe(List[I]);
          if LastWrite > 0 then
            sLastWrite := FormatDateTime('yyyy-mm-dd hh:nn:ss', LastWrite)
          else
            sLastWrite := 'N/A';
          Item.SubItems.Add(sLastWrite); // Colonne Modifié

          // Dernier accès
          lastAccess := GetFileLastAccessTimeSafe(List[I]);
          if lastAccess > 0 then
            sLastAccess := FormatDateTime('yyyy-mm-dd hh:nn:ss', lastAccess)
          else
            sLastAccess := 'N/A';
          Item.SubItems.Add(sLastAccess); // Colonne Dernier accès

          Item.GroupID := Grp.GroupID;
          Item.Data := Pointer(FFoundFiles.IndexOf(List[I]));
        end;
      end;
    end;

    // Fichiers partiels (clé -1)
    if ResultsMap.TryGetValue(-1, PartialList) then
    begin
      if PartialList.Count > 0 then
      begin
        Grp := FResultsList.Groups.Add;
        Grp.Header := Format('Fichiers partiels trouvés (%d fichiers)',
          [PartialList.Count]);
        Grp.GroupID := Grp.Index;

        HeaderItem := FResultsList.Items.Add;
        HeaderItem.Caption := '# Nom';
        HeaderItem.SubItems.Add('# Chemin complet');
        HeaderItem.SubItems.Add('# Taille');
        HeaderItem.SubItems.Add('# Modifié');
        HeaderItem.SubItems.Add('# Dernier accès');
        HeaderItem.GroupID := Grp.GroupID;
        HeaderItem.Data := Pointer(-1);

        for I := 0 to PartialList.Count - 1 do
        begin
          if SameText(ExtractFileName(PartialList[I]), 'desktop.ini') then
            Continue;

          Item := FResultsList.Items.Add;
          Item.Caption := ExtractFileName(PartialList[I]);
          Item.SubItems.Add(PartialList[I]);

          FileSize := GetFileSizeSafe(PartialList[I]);
          Item.SubItems.Add(FormatBytes(FileSize));

          LastWrite := GetFileLastWriteTimeSafe(PartialList[I]);
          if LastWrite > 0 then
            sLastWrite := FormatDateTime('yyyy-mm-dd hh:nn:ss', LastWrite)
          else
            sLastWrite := 'N/A';
          Item.SubItems.Add(sLastWrite);

          lastAccess := GetFileLastAccessTimeSafe(PartialList[I]);
          if lastAccess > 0 then
            sLastAccess := FormatDateTime('yyyy-mm-dd hh:nn:ss', lastAccess)
          else
            sLastAccess := 'N/A';
          Item.SubItems.Add(sLastAccess);

          Item.GroupID := Grp.GroupID;
          Item.Data := Pointer(FFoundFiles.IndexOf(PartialList[I]));
        end;
      end;
    end;

  finally
    FResultsList.Items.EndUpdate;
  end;
end;

procedure TJunkFileFinder.InternalStartScan(const PathsToScan: TArray<string>);
var
  I, J: Integer;
  ExpandedList: TPathEntryList;
  PathVariants: TArray<string>;
  Entry: TPathEntry;
  CurrentDir: string;
  Files: TArray<string>;
  TotalDirs: Integer;
  DirFilesCnt, FileIndex: Integer;
  TotalFilesFound, TotalBytes, BytesForFile: Int64;
  ResultsMap: TDictionary<Integer, TStringList>;
  List: TStringList;
  PartialList: TStringList;
  FileName: string;
begin
  ExpandedList := TPathEntryList.Create;
  ResultsMap := TDictionary<Integer, TStringList>.Create;
  try
    // Construire la liste de chemins étendus avec l'index de titre correspondant
    for I := Low(PathsToScan) to High(PathsToScan) do
    begin
      PathVariants := ExpandUserPaths(PathsToScan[I]);
      for J := Low(PathVariants) to High(PathVariants) do
      begin
        Entry.Path := PathVariants[J];
        Entry.TitleIndex := I;
        ExpandedList.Add(Entry);
      end;
    end;

    // Initialiser map
    for I := Low(FDefaultTitles) to High(FDefaultTitles) do
      ResultsMap.Add(I, TStringList.Create);

    TotalDirs := ExpandedList.Count;
    TotalFilesFound := 0;
    TotalBytes := 0;

    for I := 0 to ExpandedList.Count - 1 do
    begin
      CurrentDir := ExpandedList[I].Path;
      if CurrentDir = '' then
        Continue;

      if not DirectoryExists(CurrentDir) then
      begin
        DoSetProgress(CurrentDir, I + 1, TotalDirs, 0, 0);
        Continue;
      end;

      try
        try
          Files := TDirectory.GetFiles(CurrentDir, '*',
            TSearchOption.soAllDirectories);
        except
          Files := nil;
        end;

        DirFilesCnt := Length(Files);
        FileIndex := 0;
        DoSetProgress(CurrentDir, I + 1, TotalDirs, DirFilesCnt, 0);

        for J := 0 to DirFilesCnt - 1 do
        begin
          FileName := ExtractFileName(Files[J]);
          if SameText(FileName, 'desktop.ini') then
            Continue;

          BytesForFile := GetFileSizeSafe(Files[J]);
          Inc(TotalFilesFound);
          Inc(TotalBytes, BytesForFile);

          // Ajouter au master list si nouveau
          if FFoundFiles.IndexOf(Files[J]) = -1 then
            FFoundFiles.Add(Files[J]);

          // Ajouter au map pour le titre correspondant
          if ResultsMap.TryGetValue(ExpandedList[I].TitleIndex, List) then
            List.Add(Files[J]);

          Inc(FileIndex);
          if (FileIndex mod 20) = 0 then
            DoSetProgress(CurrentDir, I + 1, TotalDirs, DirFilesCnt, FileIndex);
        end;

        DoSetProgress(CurrentDir, I + 1, TotalDirs, DirFilesCnt, DirFilesCnt);
      except
        // ignorer erreurs de permission et continuer
      end;
    end;

    // Chercher globalement les fichiers partiels sous le profil utilisateur et récupérer la liste
    try
      PartialList := ScanForPartialFiles(TotalFilesFound, TotalBytes);
      try
        if (PartialList <> nil) and (PartialList.Count > 0) then
        begin
          // stocker sous la clé -1 pour affichage séparé
          ResultsMap.Add(-1, PartialList);
          PartialList := nil; // ownership transférée à ResultsMap
        end
        else
          PartialList.Free;
      except
        PartialList.Free;
        raise;
      end;
    except
      // ignorer erreurs
    end;

    // À la fin du scan : construire la ListView d'affichage en une seule passe
    if Assigned(FResultsList) then
      PopulateResultsListView(ResultsMap, TotalFilesFound, TotalBytes);

    DoFinish(True, Format('Scan terminé. %d fichiers trouvés, total %s.',
      [TotalFilesFound, FormatBytes(TotalBytes)]));

  finally
    // libérer les TStringList dans ResultsMap
    for List in ResultsMap.Values do
      List.Free;
    ResultsMap.Free;
    ExpandedList.Free;
  end;
end;

procedure TJunkFileFinder.StartScan;
var
  I: Integer;
  SelectedPaths: TList<string>;
  Arr: TArray<string>;
begin
  if not Assigned(FPathsCheckListBox) then
  begin
    DoFinish(False, 'Aucun checklist associé.');
    Exit;
  end;

  SelectedPaths := TList<string>.Create;
  try
    for I := 0 to FPathsCheckListBox.Items.Count - 1 do
      if FPathsCheckListBox.Checked[I] then
        SelectedPaths.Add(FScanPathMap[I]);

    if SelectedPaths.Count = 0 then
    begin
      DoFinish(False, 'Aucun chemin sélectionné pour le scan.');
      Exit;
    end;

    SetLength(Arr, SelectedPaths.Count);
    for I := 0 to SelectedPaths.Count - 1 do
      Arr[I] := SelectedPaths[I];

    InternalStartScan(Arr);
  finally
    SelectedPaths.Free;
  end;
end;

procedure TJunkFileFinder.ClearList;
begin
  if Assigned(FFoundFiles) then
    FFoundFiles.Clear;
  if Assigned(FResultsList) then
  begin
    FResultsList.Items.Clear;
    FResultsList.Groups.Clear;
  end;
  if Assigned(FProgressBar) then
  begin
    FProgressBar.Position := 0;
    FProgressBar.Max := 100;
  end;
end;

end.
