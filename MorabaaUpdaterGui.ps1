# Morabaa 7 optional Windows Forms front end. Run with a verified engine file.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$EnginePath,[switch]$SmokeTest)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# Owner-drawn lightweight WinForms controls; no external dependencies.
if (-not ('MorabaaUiDarkV3.ModeCard' -as [type])) {
Add-Type -ReferencedAssemblies System.Windows.Forms,System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;
using System.Runtime.InteropServices;
using System.Drawing.Text;
namespace MorabaaUiDarkV3 {
    public static class Dpi {
        [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr value);
        [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
        [DllImport("user32.dll")] static extern uint GetDpiForSystem();
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd,int attribute,ref int value,int size);
        public static IntPtr Enable(){
            try {var previous=SetThreadDpiAwarenessContext(new IntPtr(-4));if(previous!=IntPtr.Zero)return previous;} catch{}
            try {SetProcessDPIAware();}catch{} return IntPtr.Zero;
        }
        public static void Restore(IntPtr previous){if(previous!=IntPtr.Zero)try{SetThreadDpiAwarenessContext(previous);}catch{}}
        public static float Scale(){
            try {uint dpi=GetDpiForSystem();if(dpi>=96&&dpi<=384)return dpi/96f;}catch{}
            try {using(var g=Graphics.FromHwnd(IntPtr.Zero))return Math.Max(1f,g.DpiX/96f);}catch{return 1f;}
        }
        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hwnd);
        public static void FocusWindow(IntPtr hwnd){try{SetForegroundWindow(hwnd);}catch{}}
        public static void DarkTitle(IntPtr hwnd){
            try{int value=1;if(DwmSetWindowAttribute(hwnd,20,ref value,4)!=0)DwmSetWindowAttribute(hwnd,19,ref value,4);}catch{}
        }
    }
    public sealed class InputFocusForm : Form {
        public TextBox EntryBox { get; set; }
        protected override void OnShown(EventArgs e) {
            // The focus operation is optional; failure must never interrupt login.
            try {
                TextBox entry = EntryBox;
                if (entry != null && !entry.IsDisposed && entry.CanSelect) {
                    BringToFront();
                    Activate();
                    if (TopMost) Dpi.FocusWindow(Handle);
                    ActiveControl = entry;
                    entry.Select();
                    entry.Focus();
                }
            } catch (Exception ex) {
                System.Diagnostics.Debug.WriteLine("Login focus: " + ex.Message);
            }
            base.OnShown(e);
        }
    }
    public static class DrawUtil {
        public static GraphicsPath Round(RectangleF r,float radius) {
            var p=new GraphicsPath(); float d=Math.Min(Math.Min(r.Width,r.Height),radius*2);
            if(d<=0){p.AddRectangle(r);return p;}
            p.AddArc(r.X,r.Y,d,d,180,90); p.AddArc(r.Right-d,r.Y,d,d,270,90);
            p.AddArc(r.Right-d,r.Bottom-d,d,d,0,90);p.AddArc(r.X,r.Bottom-d,d,d,90,90);p.CloseFigure();return p;
        }
        public static void Fill(Graphics g,Brush b,RectangleF r,float radius) {using(var p=Round(r,radius))g.FillPath(b,p);}
        public static void Border(Graphics g,Pen pen,RectangleF r,float radius) {using(var p=Round(r,radius))g.DrawPath(pen,p);}
        public static void CenterText(Graphics g,string text,Font font,Brush brush,RectangleF r,bool rtl) {
            using(var f=new StringFormat()){f.Alignment=StringAlignment.Center;f.LineAlignment=StringAlignment.Center;if(rtl)f.FormatFlags|=StringFormatFlags.DirectionRightToLeft;g.DrawString(text,font,brush,r,f);}
        }
        public static Color Green=Color.FromArgb(58,211,131);
        public static Color Ink=Color.FromArgb(239,244,246);
        public static Color Muted=Color.FromArgb(165,179,188);
        public static float Scale(Graphics g){return Math.Max(1f,g.DpiX/96f);}
        public static void Quality(Graphics g){g.SmoothingMode=SmoothingMode.AntiAlias;g.TextRenderingHint=TextRenderingHint.ClearTypeGridFit;g.PixelOffsetMode=PixelOffsetMode.HighQuality;}
    }
    public class ModeCard : RadioButton {
        public string Title {get;set;}
        public string Subtitle {get;set;}
        public bool Server {get;set;}
        private bool hover;
        public ModeCard(){SetStyle(ControlStyles.UserPaint|ControlStyles.AllPaintingInWmPaint|ControlStyles.OptimizedDoubleBuffer|ControlStyles.ResizeRedraw,true);AutoCheck=true;Cursor=Cursors.Hand;TabStop=true;}
        protected override void OnCheckedChanged(EventArgs e){base.OnCheckedChanged(e);Invalidate();}
        protected override void OnMouseEnter(EventArgs e){base.OnMouseEnter(e);hover=true;Invalidate();}
        protected override void OnMouseLeave(EventArgs e){base.OnMouseLeave(e);hover=false;Invalidate();}
        protected override void OnGotFocus(EventArgs e){base.OnGotFocus(e);Invalidate();}
        protected override void OnLostFocus(EventArgs e){base.OnLostFocus(e);Invalidate();}
        protected override void OnPaint(PaintEventArgs e){
            Graphics g=e.Graphics;DrawUtil.Quality(g);g.Clear(Parent==null?Color.FromArgb(22,26,31):Parent.BackColor);
            float k=DrawUtil.Scale(g);
            Color border=Checked?DrawUtil.Green:Color.FromArgb(62,73,82);
            Color fill=Checked?Color.FromArgb(23,54,45):hover?Color.FromArgb(43,52,60):Color.FromArgb(31,39,46);
            using(var b=new SolidBrush(fill))DrawUtil.Fill(g,b,new RectangleF(k,k,Width-3*k,Height-3*k),13*k);
            using(var p=new Pen(border,(Checked?2.2f:1.2f)*k))DrawUtil.Border(g,p,new RectangleF(1.5f*k,1.5f*k,Width-4*k,Height-4*k),13*k);
            Color icon=Checked?DrawUtil.Green:DrawUtil.Muted;
            float x=Width/2f-14*k,y=12*k;
            using(var p=new Pen(icon,2.0f*k)){p.StartCap=LineCap.Round;p.EndCap=LineCap.Round;p.LineJoin=LineJoin.Round;
                if(Server){
                    DrawUtil.Border(g,p,new RectangleF(x,y,28*k,11*k),3*k);DrawUtil.Border(g,p,new RectangleF(x,y+15*k,28*k,11*k),3*k);
                    g.DrawLine(p,x+5*k,y+5*k,x+7*k,y+5*k);g.DrawLine(p,x+5*k,y+20*k,x+7*k,y+20*k);
                    g.DrawLine(p,x+14*k,y+5*k,x+23*k,y+5*k);g.DrawLine(p,x+14*k,y+20*k,x+23*k,y+20*k);
                }else{
                    DrawUtil.Border(g,p,new RectangleF(x,y,28*k,19*k),3*k);g.DrawLine(p,x+14*k,y+19*k,x+14*k,y+25*k);g.DrawLine(p,x+8*k,y+25*k,x+20*k,y+25*k);
                }
            }
            using(var b=new SolidBrush(Enabled?DrawUtil.Ink:DrawUtil.Muted))
            using(var title=new Font("Segoe UI",12,FontStyle.Bold)){DrawUtil.CenterText(g,Title,title,b,new RectangleF(3*k,39*k,Width-6*k,26*k),true);}
            using(var b=new SolidBrush(DrawUtil.Muted))
            using(var sub=new Font("Segoe UI",9)){DrawUtil.CenterText(g,Subtitle,sub,b,new RectangleF(3*k,68*k,Width-6*k,22*k),true);}
            if(Checked){
                using(var b=new SolidBrush(DrawUtil.Green))g.FillEllipse(b,Width-25*k,10*k,13*k,13*k);
                using(var p=new Pen(Color.FromArgb(19,43,34),1.6f*k)){g.DrawLines(p,new[]{new PointF(Width-22*k,16*k),new PointF(Width-19*k,19*k),new PointF(Width-15*k,13*k)});}
            }
            if(Focused&&ShowFocusCues)ControlPaint.DrawFocusRectangle(g,new Rectangle(5,5,Width-10,Height-10));
        }
    }
    public class ProgressTrack:Control {
        private int maximum=100,value;
        public int Maximum{get{return maximum;}set{maximum=Math.Max(1,value);Invalidate();}}
        public int Value{get{return value;}set{this.value=Math.Max(0,Math.Min(maximum,value));Invalidate();}}
        public ProgressTrack(){SetStyle(ControlStyles.UserPaint|ControlStyles.AllPaintingInWmPaint|ControlStyles.OptimizedDoubleBuffer|ControlStyles.ResizeRedraw,true);}
        protected override void OnPaint(PaintEventArgs e){
            var g=e.Graphics;DrawUtil.Quality(g);g.Clear(Parent.BackColor);
            using(var b=new SolidBrush(Color.FromArgb(49,60,69)))DrawUtil.Fill(g,b,new RectangleF(0,0,Width,Height),Height/2f);
            if(value>0)using(var b=new SolidBrush(DrawUtil.Green))DrawUtil.Fill(g,b,new RectangleF(0,0,(float)Width*value/maximum,Height),Height/2f);
        }
    }
    public class RoundButton:Button {
        private bool hover;
        public RoundButton(){SetStyle(ControlStyles.UserPaint|ControlStyles.AllPaintingInWmPaint|ControlStyles.OptimizedDoubleBuffer|ControlStyles.ResizeRedraw,true);Cursor=Cursors.Hand;FlatStyle=FlatStyle.Flat;}
        protected override void OnMouseEnter(EventArgs e){base.OnMouseEnter(e);hover=true;Invalidate();}
        protected override void OnMouseLeave(EventArgs e){base.OnMouseLeave(e);hover=false;Invalidate();}
        protected override void OnEnabledChanged(EventArgs e){base.OnEnabledChanged(e);Invalidate();}
        protected override void OnPaint(PaintEventArgs e){
            var g=e.Graphics;DrawUtil.Quality(g);g.Clear(Parent.BackColor);float k=DrawUtil.Scale(g);
            Color bg=!Enabled?Color.FromArgb(49,64,61):hover?ControlPaint.Light(BackColor,.10f):BackColor;
            using(var b=new SolidBrush(bg))DrawUtil.Fill(g,b,new RectangleF(0,0,Width,Height),9*k);
            using(var b=new SolidBrush(Enabled?ForeColor:DrawUtil.Muted))DrawUtil.CenterText(g,Text,Font,b,new RectangleF(0,0,Width,Height),true);
            if(Focused&&ShowFocusCues)ControlPaint.DrawFocusRectangle(g,new Rectangle(5,5,Width-10,Height-10));
        }
    }
    public class RoundPanel:Panel{
        public int Radius{get;set;}
        public RoundPanel(){Radius=10;SetStyle(ControlStyles.UserPaint|ControlStyles.AllPaintingInWmPaint|ControlStyles.OptimizedDoubleBuffer|ControlStyles.ResizeRedraw,true);}
        protected override void OnResize(EventArgs e){base.OnResize(e);if(Width>0&&Height>0){using(var p=DrawUtil.Round(new RectangleF(0,0,Width,Height),Radius))Region=new Region(p);}}
    }
    public class RefreshIcon:Control{
        public RefreshIcon(){SetStyle(ControlStyles.UserPaint|ControlStyles.OptimizedDoubleBuffer|ControlStyles.ResizeRedraw,true);}
        protected override void OnPaint(PaintEventArgs e){
            var g=e.Graphics;DrawUtil.Quality(g);g.Clear(Parent.BackColor);float k=DrawUtil.Scale(g);
            using(var b=new SolidBrush(Color.FromArgb(26,60,48)))DrawUtil.Fill(g,b,new RectangleF(0,0,Width,Height),12*k);
            using(var p=new Pen(DrawUtil.Green,2.6f*k)){p.StartCap=LineCap.Round;p.EndCap=LineCap.Round;g.DrawArc(p,12*k,12*k,Width-24*k,Height-24*k,35,285);g.DrawLines(p,new[]{new PointF(Width-13*k,13*k),new PointF(Width-13*k,23*k),new PointF(Width-23*k,23*k)});}
        }
    }
}
'@
}

$dpiPrevious=[MorabaaUiDarkV3.Dpi]::Enable()
try {
[Windows.Forms.Application]::EnableVisualStyles()
$dpiScale=[MorabaaUiDarkV3.Dpi]::Scale()
$blue=[Drawing.Color]::FromArgb(11,18,24)
$green=[Drawing.Color]::FromArgb(16,132,87)
$ink=[Drawing.Color]::FromArgb(239,244,246)
$muted=[Drawing.Color]::FromArgb(165,179,188)
$canvas=[Drawing.Color]::FromArgb(22,26,31)
$surface=[Drawing.Color]::FromArgb(31,39,46)
$secondary=[Drawing.Color]::FromArgb(53,64,73)
$white=[Drawing.Color]::FromArgb(235,245,242)
function Scale-ChildControls($parent,[float]$factor) {
    foreach($c in @($parent.Controls)){
        $c.SetBounds([int][Math]::Round($c.Left*$factor),[int][Math]::Round($c.Top*$factor),[int][Math]::Round($c.Width*$factor),[int][Math]::Round($c.Height*$factor))
        if($c -is [MorabaaUiDarkV3.RoundPanel]){$c.Radius=[int][Math]::Round($c.Radius*$factor)}
        if($c.HasChildren){Scale-ChildControls $c $factor}
    }
}
function Apply-DpiLayout($window) {
    $window.AutoScaleMode='None'
    $w=[int][Math]::Round($window.ClientSize.Width*$dpiScale)
    $h=[int][Math]::Round($window.ClientSize.Height*$dpiScale)
    $window.SuspendLayout()
    if($dpiScale -gt 1){Scale-ChildControls $window $dpiScale}
    $work=[Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $clientW=[Math]::Min($w,[Math]::Max(300,$work.Width-24))
    $clientH=[Math]::Min($h,[Math]::Max(220,$work.Height-50))
    $window.ClientSize=New-Object Drawing.Size($clientW,$clientH)
    if($clientW -lt $w -or $clientH -lt $h){$window.AutoScroll=$true;$window.AutoScrollMinSize=New-Object Drawing.Size($w,$h)}
    $window.ResumeLayout($true)
    $window.Add_HandleCreated({param($sender,$eventArgs)[MorabaaUiDarkV3.Dpi]::DarkTitle($sender.Handle)})
    if($window.IsHandleCreated){[MorabaaUiDarkV3.Dpi]::DarkTitle($window.Handle)}
}
$font=New-Object Drawing.Font('Segoe UI',10)
function New-Label($parent,[string]$text,[int]$x,[int]$y,[int]$w,[int]$h,[int]$size=10,[bool]$bold=$false) {
    $l=New-Object Windows.Forms.Label
    $l.Text=$text;$l.SetBounds($x,$y,$w,$h)
    $style=if($bold){[Drawing.FontStyle]::Bold}else{[Drawing.FontStyle]::Regular}
    $l.Font=New-Object Drawing.Font('Segoe UI',$size,$style)
    $l.ForeColor=$ink;$l.TextAlign=[Drawing.ContentAlignment]::MiddleRight
    $parent.Controls.Add($l);return $l
}
function New-Button($parent,[string]$text,[int]$x,[int]$y,[int]$w,[int]$h,[Drawing.Color]$color=$green) {
    $b=New-Object MorabaaUiDarkV3.RoundButton
    $b.SetBounds($x,$y,$w,$h);$b.Text=$text;$b.Font=$font
    $b.FlatStyle='Flat';$b.FlatAppearance.BorderSize=0;$b.BackColor=$color;$b.ForeColor=$white
    $parent.Controls.Add($b);return $b
}
function New-InputDialog([string]$title,[string]$message,[bool]$secret,[bool]$gate=$false) {
    $d=New-Object MorabaaUiDarkV3.InputFocusForm
    $d.Text=$title;$d.ClientSize=New-Object Drawing.Size(470,190)
    $d.StartPosition='CenterScreen';$d.FormBorderStyle='FixedDialog';$d.MaximizeBox=$false;$d.MinimizeBox=$false;$d.BackColor=$canvas
    $l=New-Label $d $message 20 12 430 65 10 $true
    $entryBox=New-Object Windows.Forms.TextBox;$entryBox.SetBounds(20,82,430,30);$entryBox.Font=$font;$entryBox.UseSystemPasswordChar=$secret
    $entryBox.BackColor=$surface;$entryBox.ForeColor=$ink;$entryBox.BorderStyle='FixedSingle'
    $d.Controls.Add($entryBox)
    $ok=New-Button $d 'تأكيد' 245 133 205 38
    $cancel=New-Button $d 'إلغاء' 20 133 205 38 $secondary
    $ok.DialogResult=[Windows.Forms.DialogResult]::OK;$cancel.DialogResult=[Windows.Forms.DialogResult]::Cancel
    $d.AcceptButton=$ok;$d.CancelButton=$cancel
    $d.ActiveControl=$entryBox
    if($gate){$d.TopMost=$true}
    $d.EntryBox=$entryBox
    Apply-DpiLayout $d
    try {
        if($d.ShowDialog() -ne [Windows.Forms.DialogResult]::OK){return $null}
        if($gate){return ($entryBox.Text -ceq '9119')}
        if($secret){$v=New-Object Security.SecureString;foreach($ch in $entryBox.Text.ToCharArray()){$v.AppendChar($ch)};return $v}
        return $entryBox.Text
    } finally {$entryBox.Clear();$d.Dispose()}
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
$form.StartPosition='CenterScreen';$form.ClientSize=New-Object Drawing.Size(720,625)
$form.FormBorderStyle='FixedSingle';$form.MaximizeBox=$false;$form.BackColor=$canvas;$form.Font=$font
$form.AutoScaleMode='None'
$header=New-Object Windows.Forms.Panel;$header.SetBounds(0,0,720,83);$header.BackColor=$surface;$form.Controls.Add($header)
$mark=New-Object MorabaaUiDarkV3.RefreshIcon;$mark.SetBounds(24,18,48,48);$header.Controls.Add($mark)
$h=New-Label $header 'Morabaa 7 Updater' 86 15 610 30 20 $true;$h.TextAlign='MiddleLeft'
$sub=New-Label $header 'أداة تحديث برنامج المربع' 86 46 610 23 10;$sub.ForeColor=$muted;$sub.TextAlign='MiddleLeft'
$modeLabel=New-Label $form 'نوع الحاسبة' 24 91 672 24 11 $true
$mainRadio=New-Object MorabaaUiDarkV3.ModeCard;$mainRadio.SetBounds(24,119,328,100);$mainRadio.Title='رئيسية';$mainRadio.Subtitle='بكب وتحديث';$mainRadio.Server=$true;$mainRadio.AccessibleName='رئيسية';$form.Controls.Add($mainRadio);$mainRadio.Checked=$true
$branchRadio=New-Object MorabaaUiDarkV3.ModeCard;$branchRadio.SetBounds(368,119,328,100);$branchRadio.Title='فرعية';$branchRadio.Subtitle='تحديث الملفات';$branchRadio.Server=$false;$branchRadio.AccessibleName='فرعية';$form.Controls.Add($branchRadio)
$pathLabel=New-Label $form 'مسار البرنامج' 475 227 221 23 10 $true
$pathHint=New-Label $form 'شغّل برنامج المربع ثم اضغط اكتشاف المسار' 24 227 441 23 9;$pathHint.ForeColor=$muted;$pathHint.TextAlign='MiddleLeft'
$pathPanel=New-Object MorabaaUiDarkV3.RoundPanel;$pathPanel.SetBounds(258,254,438,36);$pathPanel.BackColor=$surface;$form.Controls.Add($pathPanel)
$pathBox=New-Object Windows.Forms.TextBox;$pathBox.SetBounds(10,8,418,27);$pathBox.Font=$font;$pathBox.BorderStyle='None';$pathBox.BackColor=$surface;$pathBox.ForeColor=$ink;$pathPanel.Controls.Add($pathBox)
$browse=New-Button $form 'اختيار يدوي' 24 254 105 36 $secondary
$detect=New-Button $form 'اكتشاف المسار' 139 254 109 36 $green
$browse.Add_Click({
    $dlg=New-Object Windows.Forms.FolderBrowserDialog
    try {
        if($dlg.ShowDialog() -eq 'OK'){
            $pathBox.Text=$dlg.SelectedPath
            $pathHint.Text='تم اختيار المسار يدوياً';$pathHint.ForeColor=$muted
        }
    }finally{$dlg.Dispose()}
})
# Read-only detection, using exactly the updater's executable name.
# Do not select arbitrarily when multiple distinct installations are open.
function Get-LiveMorabaaPaths {
    $exeName='Morabaa 7.exe'
    $paths=@()
    foreach($proc in Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($exeName)) -ErrorAction SilentlyContinue){
        try{if($proc.Path){$paths+=$proc.Path}}catch{}
    }
    try{
        foreach($proc in Get-CimInstance -ClassName Win32_Process -Filter "Name = '$exeName'" -OperationTimeoutSec 3 -ErrorAction Stop){
            if($proc.ExecutablePath){$paths+=$proc.ExecutablePath}
        }
    }catch{}
    @($paths | Where-Object {
        (Test-Path -LiteralPath $_ -PathType Leaf -ErrorAction SilentlyContinue) -and ([IO.Path]::GetFileName($_) -ieq $exeName)
    } | Sort-Object -Unique)
}
function Set-DetectedMorabaaPath([string[]]$Paths) {
    if($Paths.Count -eq 1){
        $pathBox.Text=Split-Path -Parent $Paths[0]
        $pathHint.Text='تم اكتشاف المسار بنجاح';$pathHint.ForeColor=[MorabaaUiDarkV3.DrawUtil]::Green
        return
    }
    $pathHint.ForeColor=[Drawing.Color]::Gold
    if($Paths.Count -eq 0){
        $pathHint.Text='لم يتم العثور على البرنامج — شغّله وحاول مجدداً'
    }else{
        $pathHint.Text='يوجد أكثر من مسار — اختر المسار الصحيح يدوياً'
    }
}
$detect.Add_Click({
    $detect.Enabled=$false;$start.Enabled=$false;$browse.Enabled=$false
    $pathHint.Text='جاري البحث عن البرنامج المفتوح...';$pathHint.ForeColor=$muted
    $form.Refresh()
    try{Set-DetectedMorabaaPath @(Get-LiveMorabaaPaths)}
    catch{$pathHint.Text='تعذر اكتشاف المسار — استخدم الاختيار اليدوي';$pathHint.ForeColor=[Drawing.Color]::Gold}
    finally{$detect.Enabled=$true;$start.Enabled=(-not $releaseState.Running);$browse.Enabled=$true}
})
$tagLabel=New-Label $form 'اختر إصدار التحديث' 368 301 328 23 10 $true
$tagPanel=New-Object MorabaaUiDarkV3.RoundPanel;$tagPanel.SetBounds(368,328,328,35);$tagPanel.BackColor=$surface;$form.Controls.Add($tagPanel)
$tagBox=New-Object Windows.Forms.ComboBox;$tagBox.SetBounds(5,5,318,28);$tagBox.Font=$font;$tagBox.DropDownStyle='DropDownList';$tagBox.FlatStyle='Flat';$tagBox.BackColor=$surface;$tagBox.ForeColor=$ink;$tagBox.DropDownHeight=220;$tagBox.DrawMode='OwnerDrawFixed';$tagBox.ItemHeight=[int][Math]::Round(23*$dpiScale);$tagPanel.Controls.Add($tagBox)
$tagBox.Add_DrawItem({
    param($sender,$eventArgs)
    $index=$eventArgs.Index
    $text=if($index -ge 0){[string]$sender.Items[$index]}else{[string]$sender.SelectedItem}
    $selected=($eventArgs.State -band [Windows.Forms.DrawItemState]::Selected)
    $bg=if($selected){[Drawing.Color]::FromArgb(23,54,45)}else{$surface}
    $brush=New-Object Drawing.SolidBrush($bg)
    try{$eventArgs.Graphics.FillRectangle($brush,$eventArgs.Bounds)}finally{$brush.Dispose()}
    $flags=[Windows.Forms.TextFormatFlags]::VerticalCenter -bor [Windows.Forms.TextFormatFlags]::NoPrefix -bor [Windows.Forms.TextFormatFlags]::EndEllipsis
    [Windows.Forms.TextRenderer]::DrawText($eventArgs.Graphics,$text,$sender.Font,$eventArgs.Bounds,$ink,$flags)
})
$latestLabel='أحدث إصدار'
[void]$tagBox.Items.Add($latestLabel);$tagBox.SelectedIndex=0
$releaseStatus=New-Label $form 'جاري تحميل قائمة الإصدارات' 24 301 328 23 9;$releaseStatus.ForeColor=$muted
$refreshReleases=New-Button $form 'تحديث القائمة' 24 328 155 35 $secondary
$vaultButton=New-Button $form 'ربط السيرفر' 189 328 159 35 $secondary
$phaseLabel=New-Label $form 'جاهز للتحديث' 24 373 672 25 11 $true
$phaseBar=New-Object MorabaaUiDarkV3.ProgressTrack;$phaseBar.SetBounds(24,402,672,9);$phaseBar.Maximum=100;$form.Controls.Add($phaseBar)
$downloadLabel=New-Label $form 'التحميل: —' 454 417 242 24 10;$downloadLabel.ForeColor=$muted
$speedLabel=New-Label $form 'السرعة: —' 231 417 211 24 10;$speedLabel.ForeColor=$muted
$etaLabel=New-Label $form 'المتبقي: —' 24 417 195 24 10;$etaLabel.ForeColor=$muted
$downloadBar=New-Object MorabaaUiDarkV3.ProgressTrack;$downloadBar.SetBounds(24,445,672,9);$downloadBar.Maximum=100;$form.Controls.Add($downloadBar)
$logPanel=New-Object MorabaaUiDarkV3.RoundPanel;$logPanel.SetBounds(24,468,672,91);$logPanel.Radius=12;$logPanel.BackColor=$blue;$form.Controls.Add($logPanel)
$log=New-Object Windows.Forms.RichTextBox;$log.SetBounds(12,9,648,73);$log.BackColor=$blue;$log.ForeColor=$white
$log.Font=New-Object Drawing.Font('Consolas',10);$log.ReadOnly=$true;$log.BorderStyle='None';$log.DetectUrls=$false;$log.WordWrap=$true
$log.Text='Ready to update.'
$logPanel.Controls.Add($log)
$start=New-Button $form 'بدء التحديث' 144 573 552 42
$start.Font=New-Object Drawing.Font('Segoe UI',11,[Drawing.FontStyle]::Bold)
$close=New-Button $form 'إغلاق' 24 573 108 42 $secondary
$state=@{Running=$false;PS=$null;Job=$null;Context=$null;InfoIndex=0;WarnIndex=0;ErrorIndex=0}
$releaseState=@{Running=$false;PS=$null;Job=$null}
$releaseTimer=New-Object Windows.Forms.Timer;$releaseTimer.Interval=200
function Set-ReleaseChoices([string[]]$Tags){
    $selected=[string]$tagBox.SelectedItem
    $tagBox.Items.Clear();[void]$tagBox.Items.Add($latestLabel)
    foreach($tag in $Tags){if(-not [string]::IsNullOrWhiteSpace($tag) -and $tag -ne $latestLabel){[void]$tagBox.Items.Add($tag)}}
    $index=$tagBox.Items.IndexOf($selected)
    $tagBox.SelectedIndex=if($index -ge 0){$index}else{0}
    $releaseStatus.Text="الإصدارات المتوفرة: $($tagBox.Items.Count-1)";$releaseStatus.ForeColor=$muted
}
function Start-ReleaseRefresh {
    if($state.Running -or $releaseState.Running){return}
    $ps=[PowerShell]::Create()
    try{
        # Reuse only the verified version parser and release listing; no updater actions run here.
        $tokens=$null;$errors=$null
        $ast=[Management.Automation.Language.Parser]::ParseFile($EnginePath,[ref]$tokens,[ref]$errors)
        if($errors.Count){throw 'Cannot parse updater engine.'}
        $fn=$ast.FindAll({param($a)$a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -in @('ConvertTo-MorabaaReleaseVersion','Get-AvailableReleaseTags')},$false)
        if($fn.Count -ne 2){throw 'Release list functions are missing.'}
        $source=($fn | ForEach-Object {$_.Extent.Text}) -join [Environment]::NewLine
        $null=$ps.AddScript($source+[Environment]::NewLine+'Get-AvailableReleaseTags')
        $releaseState.PS=$ps;$releaseState.Job=$ps.BeginInvoke();$releaseState.Running=$true
        $refreshReleases.Enabled=$false;$start.Enabled=$false;$releaseStatus.Text='جاري جلب الإصدارات...'
        $releaseTimer.Start()
    }catch{
        $ps.Dispose();$releaseStatus.Text='تعذر جلب القائمة — أعد المحاولة';$releaseStatus.ForeColor=[Drawing.Color]::Gold
    }
}
$releaseTimer.Add_Tick({
    if(-not $releaseState.Running -or -not $releaseState.Job.IsCompleted){return}
    $releaseTimer.Stop()
    try{
        $result=@($releaseState.PS.EndInvoke($releaseState.Job) | ForEach-Object {[string]$_})
        if($releaseState.PS.HadErrors){throw 'GitHub release list request failed.'}
        Set-ReleaseChoices $result
    }catch{$releaseStatus.Text='تعذر جلب القائمة — أعد المحاولة';$releaseStatus.ForeColor=[Drawing.Color]::Gold}
    finally{
        $releaseState.PS.Dispose();$releaseState.PS=$null;$releaseState.Running=$false
        $refreshReleases.Enabled=$true;$start.Enabled=$true
    }
})
$refreshReleases.Add_Click({Start-ReleaseRefresh})
$vaultButton.Add_Click({
    if($state.Running -or $releaseState.Running){return}
    $id=New-InputDialog 'Cloudflare Access' 'أدخل Client ID الخاص بالجهاز المخول (مرة واحدة)' $false
    if([string]::IsNullOrWhiteSpace($id)){return}
    $secure=New-InputDialog 'Cloudflare Access' 'أدخل Client Secret الخاص بالجهاز المخول' $true
    if($null -eq $secure){return}
    try{
        $tokens=$null;$errors=$null
        $ast=[Management.Automation.Language.Parser]::ParseFile($EnginePath,[ref]$tokens,[ref]$errors)
        if($errors.Count){throw 'Engine parse failed.'}
        $names=@('Get-VaultCredentialPath','Invoke-MorabaaVault','Save-VaultCredentials')
        $funcs=@($ast.FindAll({param($a)$a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -in $names},$false))
        if($funcs.Count -ne $names.Count){throw 'Credential functions missing.'}
        $form.Cursor=[Windows.Forms.Cursors]::WaitCursor
        foreach($fn in $funcs){. ([scriptblock]::Create($fn.Extent.Text))}
        Save-VaultCredentials $id.Trim() $secure
        [void][Windows.Forms.MessageBox]::Show($form,'تم ربط هذا المستخدم بالسيرفر وحفظ صلاحية الوصول مشفرة.','تم الربط','OK','Information')
    }catch{
        [void][Windows.Forms.MessageBox]::Show($form,'تعذر الربط. تحقق من Client ID و Client Secret وصلاحية الوصول إلى السيرفر.','فشل الربط','OK','Warning')
    }finally{$secure.Dispose();$form.Cursor=[Windows.Forms.Cursors]::Default}
})
if(-not $SmokeTest){$form.Add_Shown({Start-ReleaseRefresh})}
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
            $downloadLabel.Text="التحميل: $([char]0x200E)$percent%$([char]0x200E)";$speedLabel.Text="السرعة: $([char]0x200E)$($Matches[2])B/s$([char]0x200E)";$etaLabel.Text="المتبقي: $([char]0x200E)$($Matches[5])$([char]0x200E)"
            continue
        }
        if($line -match '(\d+(?:\.\d+)?)%'){
            $n=[double]::Parse($Matches[1],[Globalization.CultureInfo]::InvariantCulture)
            $downloadBar.Value=[int][Math]::Min(100,[Math]::Max(0,$n));$downloadLabel.Text="التحميل: $($downloadBar.Value)%"
            if($line -match '#'){continue}
        }
        if($line -match 'Verified (LAN update|GitHub download|cached download)'){$downloadBar.Value=100;$downloadLabel.Text='التحميل: 100% — تم التحقق';$etaLabel.Text='المتبقي: 0'}
        if($line -match 'Automatically detected: (.+)$'){$pathBox.Text=Split-Path -Parent $Matches[1];$pathHint.Text='تم اكتشاف المسار بنجاح';$pathHint.ForeColor=[MorabaaUiDarkV3.DrawUtil]::Green}
        if($line -match 'Falling back to GitHub'){$downloadBar.Value=0;$downloadLabel.Text='التحميل من GitHub';$speedLabel.Text='السرعة: —';$etaLabel.Text='المتبقي: —'}
        $c=$color
        if($line -match 'UPDATE FAILED|ROLLBACK INCOMPLETE'){$c=[Drawing.Color]::LightCoral}
        elseif($line -match 'verified|successfully|Rollback complete'){$c=[Drawing.Color]::PaleGreen}
        Add-Log $line $c
    }
}
function Handle-Request($request) {
    $msg=[string]$request.Message
    if($request.Secure){
        $value=New-InputDialog 'SQL' 'تعذر الحصول على كلمة مرور SQL تلقائياً. أدخلها يدوياً.' $true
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
            elseif($state.Context.VersionBlocked){$phaseLabel.Text='تم منع التحديث لحماية إصدار البرنامج'}
            else{$phaseLabel.Text='التحديث لم يكتمل — راجع سجل الأخطاء'}
            $state.PS.Dispose();$state.PS=$null;$state.Running=$false
            $start.Enabled=$true;$close.Enabled=$true;$mainRadio.Enabled=$true;$branchRadio.Enabled=$true;$pathBox.Enabled=$true;$browse.Enabled=$true;$detect.Enabled=$true;$tagBox.Enabled=$true;$refreshReleases.Enabled=$true;$vaultButton.Enabled=$true
            if($ok){
                $msg=if($state.Context.ArchiveWarning){'اكتمل التحديث، لكن تعذر ضغط فولدر البرنامج القديم. راجع السجل. تم تنفيذ بكب SQL ونسخة الاسترجاع الوقائية.'}else{'اكتملت عملية التحديث بنجاح. تأكد من فتح برنامج المربع بصورة صحيحة.'}
                $icon=if($state.Context.ArchiveWarning){'Warning'}else{'Information'}
                [void][Windows.Forms.MessageBox]::Show($form,$msg,'اكتمل التحديث','OK',$icon)
            }elseif($state.Context.VersionBlocked){
                [void][Windows.Forms.MessageBox]::Show($form,('لا يمكن تثبيت إصدار أقدم من الموجود، أو تعذر التحقق من الإصدار.'+[Environment]::NewLine+$state.Context.VersionBlocked),'تم منع التحديث','OK','Warning')
            }
        }
    } catch {Add-Log $_.Exception.Message ([Drawing.Color]::LightCoral)}
    finally{if($state.Running){$timer.Start()}}
})
$start.Add_Click({
    if($state.Running -or $releaseState.Running){return}
    $answer=[Windows.Forms.MessageBox]::Show('هل تم حفظ العمل وإغلاق البرنامج في كل الفرعيات المرتبطة؟','تأكيد بدء التحديث','YesNo','Question')
    if($answer -ne 'Yes'){return}
    $log.Clear();$phaseBar.Value=0;$downloadBar.Value=0;$downloadLabel.Text='التحميل: —';$speedLabel.Text='السرعة: —';$etaLabel.Text='المتبقي: —'
    $presets=@{}
    $presets['PC Type: Press Enter for MAIN, or type 0 for BRANCH']=if($mainRadio.Checked){''}else{'0'}
    $presets['Release tag (e.g. 684.5; Enter for latest)']=if($tagBox.SelectedIndex -le 0){''}else{[string]$tagBox.SelectedItem}
    $context=[hashtable]::Synchronized(@{Presets=$presets;SelectedRelease=$presets['Release tag (e.g. 684.5; Enter for latest)'];InstallPath=$pathBox.Text.Trim();ManualPath=(-not [string]::IsNullOrWhiteSpace($pathBox.Text));Requests=(New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]');Result=$null;ArchiveWarning=$false;VersionBlocked=$null})
    $ps=[PowerShell]::Create()
    try{
        $null=$ps.AddCommand($EnginePath).AddParameter('UiContext',$context)
        $state.PS=$ps;$state.Context=$context;$state.InfoIndex=0;$state.WarnIndex=0;$state.ErrorIndex=0
        $state.Job=$ps.BeginInvoke();$state.Running=$true
        $start.Enabled=$false;$close.Enabled=$false;$mainRadio.Enabled=$false;$branchRadio.Enabled=$false;$pathBox.Enabled=$false;$browse.Enabled=$false;$detect.Enabled=$false;$tagBox.Enabled=$false;$refreshReleases.Enabled=$false;$vaultButton.Enabled=$false
        $phaseLabel.Text='جاري بدء التحديث...';$timer.Start()
    }catch{$ps.Dispose();Add-Log $_.Exception.Message ([Drawing.Color]::LightCoral)}
})
$close.Add_Click({$form.Close()})
$form.Add_FormClosing({param($sender,$eventArgs)if($state.Running){$eventArgs.Cancel=$true;[void][Windows.Forms.MessageBox]::Show('انتظر انتهاء التحديث أو استخدم إعادة المحاولة / الإلغاء عند ظهورها.','التحديث قيد التشغيل','OK','Warning')}})
$form.Add_FormClosed({$timer.Stop();$timer.Dispose();$releaseTimer.Stop();$releaseTimer.Dispose();if($releaseState.PS){try{$releaseState.PS.Stop()}catch{};$releaseState.PS.Dispose()}})
Apply-DpiLayout $form
if($SmokeTest){
    $form.CreateControl()
    if($form.Controls.Count -lt 10 -or -not $mainRadio.Checked){throw 'Form construction failed'}
    $branchRadio.Checked=$true
    if($mainRadio.Checked -or -not $branchRadio.Checked){throw 'Branch selection failed'}
    $mainRadio.Checked=$true
    if(-not $mainRadio.Checked -or $branchRadio.Checked){throw 'Main selection failed'}
    Set-DetectedMorabaaPath @('C:\Test Morabaa\Morabaa 7.exe')
    if($pathBox.Text -ne 'C:\Test Morabaa'){throw 'Path detection display failed'}
    Set-DetectedMorabaaPath @()
    if($pathBox.Text -ne 'C:\Test Morabaa'){throw 'Empty discovery overwrote the path'}
    Set-DetectedMorabaaPath @('C:\Test Morabaa\Morabaa 7.exe','D:\Other\Morabaa 7.exe')
    if($pathBox.Text -ne 'C:\Test Morabaa'){throw 'Multiple discovery overwrote the path'}
    $pathBox.Clear();$pathHint.Text='شغّل برنامج المربع ثم اضغط اكتشاف المسار';$pathHint.ForeColor=$muted
    Set-ReleaseChoices @('684.5','684.4')
    if($tagBox.Items.Count -ne 3 -or $tagBox.SelectedIndex -ne 0){throw 'Release dropdown failed'}
    $tagBox.SelectedIndex=2
    if($tagBox.SelectedItem -ne '684.4'){throw 'Older release selection failed'}
    $tagBox.SelectedIndex=1
    Show-EngineMessage 'STEP: Download and verify update'
    Show-EngineMessage ' 75 183.8M 75 137.8M 0 0 8.5M 0 00:21 00:15 00:06 8.4M'
    if($phaseBar.Value -ne 23 -or $downloadBar.Value -ne 75){throw 'Progress rendering test failed'}
    $form.Dispose();Write-Output 'GUI SMOKE TEST PASSED';return
}
[void]$form.ShowDialog()
$form.Dispose()

} finally { [MorabaaUiDarkV3.Dpi]::Restore($dpiPrevious) }
