# Morabaa 7 optional Windows Forms front end. Run with a verified engine file.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$EnginePath,[switch]$SmokeTest)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$blue=[Drawing.Color]::FromArgb(15,34,51)
$green=[Drawing.Color]::FromArgb(16,132,100)
$ink=[Drawing.Color]::FromArgb(33,47,62)
$muted=[Drawing.Color]::FromArgb(103,116,129)
$canvas=[Drawing.Color]::FromArgb(244,247,249)
$white=[Drawing.Color]::White
$font=New-Object Drawing.Font('Segoe UI',10)
function New-Label($parent,[string]$text,[int]$x,[int]$y,[int]$w,[int]$h,[int]$size=10,[bool]$bold=$false) {
    $l=New-Object Windows.Forms.Label
    $l.Text=$text;$l.SetBounds($x,$y,$w,$h)
    $style=if($bold){[Drawing.FontStyle]::Bold}else{[Drawing.FontStyle]::Regular}
    $l.Font=New-Object Drawing.Font('Segoe UI',$size,$style)
    $l.ForeColor=$ink;$l.TextAlign=[Drawing.ContentAlignment]::MiddleRight
    if($text -match '[\u0600-\u06FF]'){$l.RightToLeft='Yes'}
    $parent.Controls.Add($l);return $l
}
function New-Button($parent,[string]$text,[int]$x,[int]$y,[int]$w,[int]$h,[Drawing.Color]$color=$green) {
    $b=New-Object Windows.Forms.Button
    $b.SetBounds($x,$y,$w,$h);$b.Text=$text;$b.Font=$font
    $b.FlatStyle='Flat';$b.FlatAppearance.BorderSize=0;$b.BackColor=$color;$b.ForeColor=$white
    $parent.Controls.Add($b);return $b
}
function New-InputDialog([string]$title,[string]$message,[bool]$secret,[bool]$gate=$false) {
    $d=New-Object Windows.Forms.Form
    $d.Text=$title;$d.ClientSize=New-Object Drawing.Size(470,190)
    $d.StartPosition='CenterScreen';$d.FormBorderStyle='FixedDialog';$d.MaximizeBox=$false;$d.MinimizeBox=$false;$d.BackColor=$canvas
    $l=New-Label $d $message 20 12 430 65 10 $true
    $input=New-Object Windows.Forms.TextBox;$input.SetBounds(20,82,430,30);$input.Font=$font;$input.UseSystemPasswordChar=$secret
    $d.Controls.Add($input)
    $ok=New-Button $d 'تأكيد' 245 133 205 38
    $cancel=New-Button $d 'إلغاء' 20 133 205 38 $muted
    $ok.DialogResult=[Windows.Forms.DialogResult]::OK;$cancel.DialogResult=[Windows.Forms.DialogResult]::Cancel
    $d.AcceptButton=$ok;$d.CancelButton=$cancel
    try {
        if($d.ShowDialog() -ne [Windows.Forms.DialogResult]::OK){return $null}
        if($gate){return ($input.Text -ceq '9119')}
        if($secret){$v=New-Object Security.SecureString;foreach($ch in $input.Text.ToCharArray()){$v.AppendChar($ch)};return $v}
        return $input.Text
    } finally {$input.Clear();$d.Dispose()}
}
if(-not $SmokeTest){
    while($true){
        $gate=New-InputDialog 'Morabaa 7 Updater' 'أدخل رمز الدخول إلى أداة التحديث' $true $true
        if($null -eq $gate){return}
        if($gate){break}
        [void][Windows.Forms.MessageBox]::Show('رمز الدخول غير صحيح.','تنبيه','OK','Warning')
    }
}
$form=New-Object Windows.Forms.Form
$form.Text='Morabaa 7 Updater | أداة تحديث المربع'
$form.StartPosition='CenterScreen';$form.ClientSize=New-Object Drawing.Size(850,645)
$form.FormBorderStyle='FixedSingle';$form.MaximizeBox=$false;$form.BackColor=$canvas;$form.Font=$font
$form.AutoScaleMode='None'
$header=New-Object Windows.Forms.Panel;$header.SetBounds(0,0,850,83);$header.BackColor=$blue;$form.Controls.Add($header)
$h=New-Label $header 'Morabaa 7 Updater' 24 12 802 31 21 $true;$h.ForeColor=$white
$sub=New-Label $header 'أداة تحديث المربع | تحديث آمن للرئيسية والفرعيات' 24 49 802 24 11;$sub.ForeColor=[Drawing.Color]::FromArgb(195,216,224)
$modeLabel=New-Label $form 'نوع الحاسبة' 24 93 802 24 11 $true
$mainRadio=New-Object Windows.Forms.RadioButton;$mainRadio.SetBounds(440,120,386,48);$mainRadio.Text='رئيسية — بكب قاعدة البيانات وتحديث';$mainRadio.RightToLeft='Yes';$mainRadio.Font=$font;$mainRadio.BackColor=$white;$mainRadio.Checked=$true;$form.Controls.Add($mainRadio)
$branchRadio=New-Object Windows.Forms.RadioButton;$branchRadio.SetBounds(24,120,386,48);$branchRadio.Text='فرعية — تحديث الملفات فقط';$branchRadio.RightToLeft='Yes';$branchRadio.Font=$font;$branchRadio.BackColor=$white;$form.Controls.Add($branchRadio)
$pathLabel=New-Label $form 'مسار البرنامج (اختياري؛ يكتشفه السكربت تلقائياً)' 24 176 802 24 10 $true
$pathBox=New-Object Windows.Forms.TextBox;$pathBox.SetBounds(126,204,700,29);$pathBox.Font=$font;$form.Controls.Add($pathBox)
$browse=New-Button $form 'اختيار المسار' 24 203 93 31 $muted
$browse.Add_Click({$dlg=New-Object Windows.Forms.FolderBrowserDialog;try{if($dlg.ShowDialog() -eq 'OK'){$pathBox.Text=$dlg.SelectedPath}}finally{$dlg.Dispose()}})
$tagLabel=New-Label $form 'الإصدار (اتركه فارغاً للأحدث)' 440 244 386 24 10 $true
$tagBox=New-Object Windows.Forms.TextBox;$tagBox.SetBounds(440,272,386,28);$tagBox.Font=$font;$form.Controls.Add($tagBox)
$notice=New-Label $form 'قبل التحديث: احفظ العمل وأغلق البرنامج في الفرعيات.' 24 244 386 56 10;$notice.ForeColor=$muted
$phaseLabel=New-Label $form 'جاهز للتحديث' 24 309 802 24 11 $true
$phaseBar=New-Object Windows.Forms.ProgressBar;$phaseBar.SetBounds(24,338,802,12);$phaseBar.Maximum=100;$form.Controls.Add($phaseBar)
$downloadLabel=New-Label $form 'التحميل: —' 24 357 802 24 10
$downloadBar=New-Object Windows.Forms.ProgressBar;$downloadBar.SetBounds(24,384,802,14);$downloadBar.Maximum=100;$form.Controls.Add($downloadBar)
$log=New-Object Windows.Forms.RichTextBox;$log.SetBounds(24,411,802,159);$log.BackColor=$blue;$log.ForeColor=$white
$log.Font=New-Object Drawing.Font('Consolas',10);$log.ReadOnly=$true;$log.BorderStyle='None';$log.DetectUrls=$false;$log.WordWrap=$true
$form.Controls.Add($log)
$start=New-Button $form 'بدء التحديث' 440 585 386 43
$close=New-Button $form 'إغلاق' 24 585 386 43 $muted
$state=@{Running=$false;PS=$null;Job=$null;Context=$null;InfoIndex=0;WarnIndex=0;ErrorIndex=0}
$timer=New-Object Windows.Forms.Timer;$timer.Interval=180
$phaseNames=@{
'Find installation'=@(8,'اكتشاف مسار البرنامج')
'Choose PC type'=@(12,'تحديد نوع الحاسبة')
'Create temporary workspace'=@(16,'تهيئة ملفات التحديث')
'Download and verify update'=@(23,'تحميل التحديث والتحقق منه')
'Extract and validate ZIP'=@(45,'فك الضغط والتحقق')
'Close program processes'=@(52,'إغلاق البرنامج')
'SQL backup (re-enter password on retry)'=@(62,'أخذ بكب قاعدة البيانات')
'Archive previous application folder'=@(72,'نسخ ملفات البرنامج القديمة')
'Update files (with automatic rollback)'=@(82,'استبدال الملفات مع حماية الاسترجاع')
'Clean temporary files'=@(94,'تنظيف الملفات المؤقتة')
'Start Morabaa'=@(98,'فتح البرنامج')
}
function Add-Log([string]$message,[Drawing.Color]$color=$white) {
    if([string]::IsNullOrWhiteSpace($message)){return}
    $log.SelectionStart=$log.TextLength;$log.SelectionColor=$color
    $log.AppendText($message+[Environment]::NewLine);$log.ScrollToCaret()
}
function Show-EngineMessage([string]$message,[Drawing.Color]$color=$white) {
    foreach($line in ($message -split '[\r\n]+')){
        if($line -match '^STEP: (.+)$'){
            $name=$Matches[1]
            if($phaseNames.ContainsKey($name)){$phaseBar.Value=[int]$phaseNames[$name][0];$phaseLabel.Text=[string]$phaseNames[$name][1]}
        }
        if($line -match '^(?:\s*)(\d{1,3})\s+\S+\s+\d{1,3}\s+\S+\s+\d{1,3}\s+\S+\s+(\S+)\s+\S+\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)'){
            $percent=[Math]::Min(100,[int]$Matches[1]);$downloadBar.Value=$percent
            $downloadLabel.Text="التحميل: $percent% | السرعة: $($Matches[2])/s | المتبقي: $($Matches[5])"
            continue
        }
        if($line -match '(\d+(?:\.\d+)?)%'){
            $n=[double]::Parse($Matches[1],[Globalization.CultureInfo]::InvariantCulture)
            $downloadBar.Value=[int][Math]::Min(100,[Math]::Max(0,$n));$downloadLabel.Text="التحميل: $($downloadBar.Value)%"
            if($line -match '#'){continue}
        }
        if($line -match 'Verified (LAN update|GitHub download|cached download)'){$downloadBar.Value=100;$downloadLabel.Text='التحميل: 100% — تم التحقق'}
        if($line -match 'Automatically detected: (.+)$'){$pathBox.Text=$Matches[1]}
        if($line -match 'Falling back to GitHub'){$downloadBar.Value=0;$downloadLabel.Text='جاري التحميل من GitHub'}
        $c=$color
        if($line -match 'UPDATE FAILED|ROLLBACK INCOMPLETE'){$c=[Drawing.Color]::LightCoral}
        elseif($line -match 'verified|successfully|Rollback complete'){$c=[Drawing.Color]::PaleGreen}
        Add-Log $line $c
    }
}
function Handle-Request($request) {
    $msg=[string]$request.Message
    if($request.Secure){
        $value=New-InputDialog 'SQL' 'أدخل كلمة مرور SQL مرة واحدة؛ تحفظ مشفرة بعد نجاح الاتصال.' $true
        if($null -eq $value){$value=New-Object Security.SecureString}
    } elseif($msg -match '^Enter = retry this step'){
        $action=if($msg -match 'skip'){'تخطي'}else{'إلغاء التحديث'}
        $answer=[Windows.Forms.MessageBox]::Show("تعذر إكمال الخطوة. اضغط نعم لإعادة المحاولة، لا من أجل $action.",'إعادة المحاولة','YesNo','Warning')
        $value=if($answer -eq 'Yes'){''}else{'0'}
    } elseif($msg -match 'installation|full path'){
        $value=New-InputDialog 'مسار البرنامج' "أدخل المسار الكامل أو رقم التثبيت الصحيح.`n$msg" $false
        if($null -eq $value){$value=''}
    } else {
        $value=New-InputDialog 'Morabaa 7' $msg $false
        if($null -eq $value){$value=''}
    }
    $request.Value=$value;$request.Signal.Set()
}
function Drain-Engine {
    if(-not $state.PS){return}
    $streams=$state.PS.Streams
    while($state.InfoIndex -lt $streams.Information.Count){$record=$streams.Information[$state.InfoIndex];$state.InfoIndex++;Show-EngineMessage ([string]$record.MessageData)}
    while($state.WarnIndex -lt $streams.Warning.Count){$record=$streams.Warning[$state.WarnIndex];$state.WarnIndex++;Show-EngineMessage ([string]$record.Message) ([Drawing.Color]::Gold)}
    while($state.ErrorIndex -lt $streams.Error.Count){$record=$streams.Error[$state.ErrorIndex];$state.ErrorIndex++;Show-EngineMessage ([string]$record) ([Drawing.Color]::LightCoral)}
}
$timer.Add_Tick({
    $timer.Stop()
    try {
        if(-not $state.Running){return}
        Drain-Engine
        $request=$null
        while($state.Context.Requests.TryDequeue([ref]$request)){Handle-Request $request;$request=$null}
        if($state.Job.IsCompleted){
            try{$null=$state.PS.EndInvoke($state.Job)}catch{Add-Log $_.Exception.Message ([Drawing.Color]::LightCoral)}
            Drain-Engine
            $ok=($state.Context.Result -eq $true)
            if($ok){$phaseLabel.Text='اكتمل التحديث — تأكد من فتح البرنامج';$phaseBar.Value=100}
            else{$phaseLabel.Text='التحديث لم يكتمل — راجع سجل الأخطاء'}
            $state.PS.Dispose();$state.PS=$null;$state.Running=$false
            $start.Enabled=$true;$close.Enabled=$true;$mainRadio.Enabled=$true;$branchRadio.Enabled=$true;$pathBox.Enabled=$true;$browse.Enabled=$true;$tagBox.Enabled=$true
        }
    } catch {Add-Log $_.Exception.Message ([Drawing.Color]::LightCoral)}
    finally{if($state.Running){$timer.Start()}}
})
$start.Add_Click({
    if($state.Running){return}
    $answer=[Windows.Forms.MessageBox]::Show('هل تم حفظ العمل وإغلاق البرنامج في كل الفرعيات المرتبطة؟','تأكيد بدء التحديث','YesNo','Question')
    if($answer -ne 'Yes'){return}
    $log.Clear();$phaseBar.Value=0;$downloadBar.Value=0;$downloadLabel.Text='التحميل: —'
    $presets=@{}
    $presets['PC Type: Press Enter for MAIN, or type 0 for BRANCH']=if($mainRadio.Checked){''}else{'0'}
    $presets['Release tag (e.g. 684.5; Enter for latest)']=$tagBox.Text.Trim()
    $context=[hashtable]::Synchronized(@{Presets=$presets;InstallPath=$pathBox.Text.Trim();ManualPath=(-not [string]::IsNullOrWhiteSpace($pathBox.Text));Requests=(New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]');Result=$null})
    $ps=[PowerShell]::Create()
    try{
        $null=$ps.AddCommand($EnginePath).AddParameter('UiContext',$context)
        $state.PS=$ps;$state.Context=$context;$state.InfoIndex=0;$state.WarnIndex=0;$state.ErrorIndex=0
        $state.Job=$ps.BeginInvoke();$state.Running=$true
        $start.Enabled=$false;$close.Enabled=$false;$mainRadio.Enabled=$false;$branchRadio.Enabled=$false;$pathBox.Enabled=$false;$browse.Enabled=$false;$tagBox.Enabled=$false
        $phaseLabel.Text='جاري بدء التحديث...';$timer.Start()
    }catch{$ps.Dispose();Add-Log $_.Exception.Message ([Drawing.Color]::LightCoral)}
})
$close.Add_Click({$form.Close()})
$form.Add_FormClosing({param($sender,$eventArgs)if($state.Running){$eventArgs.Cancel=$true;[void][Windows.Forms.MessageBox]::Show('انتظر انتهاء التحديث أو استخدم إعادة المحاولة / الإلغاء عند ظهورها.','التحديث قيد التشغيل','OK','Warning')}})
$form.Add_FormClosed({$timer.Stop();$timer.Dispose()})
if($SmokeTest){
    $form.CreateControl()
    if($form.Controls.Count -lt 15 -or -not $mainRadio.Checked){throw 'Form construction failed'}
    Show-EngineMessage 'STEP: Download and verify update'
    Show-EngineMessage ' 75 183.8M 75 137.8M 0 0 8.5M 0 00:21 00:15 00:06 8.4M'
    if($phaseBar.Value -ne 23 -or $downloadBar.Value -ne 75){throw 'Progress rendering test failed'}
    $form.Dispose();Write-Output 'GUI SMOKE TEST PASSED';return
}
[void]$form.ShowDialog()
$form.Dispose()
