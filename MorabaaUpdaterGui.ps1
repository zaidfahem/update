# Morabaa 7 optional Windows Forms front end. Run with a verified engine file.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$EnginePath,[switch]$SmokeTest,[Threading.EventWaitHandle]$ReadySignal)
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
    if($gate -and $ReadySignal){$d.Add_Shown({[void]$ReadySignal.Set()})}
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
function Initialize-LinkType {
if(!('MorabaaLinkV3.Session' -as [type])){
Add-Type -ReferencedAssemblies System.IO.Compression.dll,System.dll,System.Core.dll -TypeDefinition @'
using System;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Net.Sockets;
using System.Net.Security;
using System.Security.Cryptography;
using System.Security.Authentication;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.RegularExpressions;
using System.Collections.Generic;
using System.Threading;
namespace MorabaaLinkV3 {
 public sealed class Session : IDisposable {
  public volatile string Status="Ready",Error="",Code="",Result="";
  public volatile string Number="";
  public DateTime Expires;
  volatile UdpClient beacon;
  static string MakeNumber(){
   byte[] b=new byte[4];uint n;
   using(var rng=RandomNumberGenerator.Create()){
    do{rng.GetBytes(b);n=BitConverter.ToUInt32(b,0);}while(n>=4200000000U);
   }
   return (n%100000000U).ToString("D8",System.Globalization.CultureInfo.InvariantCulture);
  }
  void Advertise(List<IPAddress> ips,List<int> masks,string pin){
   try{
    using(var udp=new UdpClient(new IPEndPoint(IPAddress.Any,Port))){
     beacon=udp;udp.Client.ReceiveTimeout=700;
     while(!stop&&DateTime.UtcNow<Expires){
      IPEndPoint peer=null;byte[] q;
      try{q=udp.Receive(ref peer);}catch(SocketException){continue;}
      if(q.Length!=27)continue;
      int index=-1;
      for(int i=0;i<ips.Count;i++)if(SameNet(ips[i],peer.Address,masks[i])&&(index<0||masks[i]>masks[index]))index=i;
      if(index<0)continue;
      IPAddress address=ips[index];int prefix=masks[index];
      string query=Encoding.ASCII.GetString(q);
      if(!Regex.IsMatch(query,@"^M7-FIND-V2:[0-9A-F]{16}$"))continue;
      byte[] reply=Encoding.ASCII.GetBytes(query+"|"+address+"/"+prefix+"-"+pin);
      try{udp.Send(reply,reply.Length,new IPEndPoint(peer.Address,peer.Port));}catch(SocketException){}
      Thread.Sleep(40);
     }
    }
   }catch(SocketException){}catch(ObjectDisposedException){}
  }
  public static string[] Discover(string local){
   var address=IPAddress.Parse(local);
   if(!Private(address))throw new IOException("Select a private IPv4 address");
   var found=new List<string>();
   using(var udp=new UdpClient(new IPEndPoint(address,0))){
    udp.EnableBroadcast=true;udp.Client.ReceiveTimeout=160;
    byte[] nonce=new byte[8];using(var rng=RandomNumberGenerator.Create())rng.GetBytes(nonce);
    string query="M7-FIND-V2:"+Hex(nonce);byte[] msg=Encoding.ASCII.GetBytes(query);
    var clock=System.Diagnostics.Stopwatch.StartNew();long next=0;
    while(clock.ElapsedMilliseconds<1250&&found.Count<8){
     if(clock.ElapsedMilliseconds>=next){
      next+=500;udp.Send(msg,msg.Length,new IPEndPoint(IPAddress.Broadcast,Port));
     }
     IPEndPoint peer=null;byte[] data;
     try{data=udp.Receive(ref peer);}catch(SocketException){continue;}
     if(peer.Port!=Port||data.Length>96||!Private(peer.Address))continue;
     string s=Encoding.ASCII.GetString(data);
     if(!s.StartsWith(query+"|"+peer.Address+"/",StringComparison.Ordinal))continue;
     string entry=s.Substring(query.Length+1);
     if(Regex.IsMatch(entry,@"^[0-9.]+/[0-9]{1,2}-[A-F0-9]{32}$")&&!found.Contains(entry))found.Add(entry);
    }
   }
   return found.ToArray();
  }
  public volatile int Percent=0;
  public volatile bool Finished=false;
  volatile bool stop;

  volatile TcpClient active;
  const int Port=18767;
  static string Hex(byte[] b){return BitConverter.ToString(b).Replace("-","");}
  static string Digest(Stream s){using(var h=SHA256.Create())return Hex(h.ComputeHash(s));}
  public static string Pin(X509Certificate cert){using(var h=SHA256.Create())return Hex(h.ComputeHash(cert.GetRawCertData())).Substring(0,32);}
  public static bool SameNet(IPAddress a,IPAddress b,int prefix){
   byte[] x=a.GetAddressBytes(),y=b.GetAddressBytes();
   if(x.Length!=4||y.Length!=4||prefix<8||prefix>30)return false;
   for(int i=0;i<prefix;i++)if(((x[i/8]^y[i/8])&(128>>(i%8)))!=0)return false;
   return true;
  }
  public static bool Private(IPAddress ip){
   byte[] b=ip.GetAddressBytes();
   return b.Length==4 && (b[0]==10||b[0]==192&&b[1]==168||b[0]==172&&b[1]>=16&&b[1]<=31);
  }
  public static bool Omit(string path){
   return Regex.IsMatch(path,@"(^|[\\/])(Agent4?|\.chrome-session|CacheStorage|Cache|Code Cache|GPUCache|Logs?|Temp|Backups?|Backup Before Update|\.git|\.vs|User Data|Local Storage|Session Storage|Cookies|Network|\.env[^\\/]*|desktop\.ini|thumbs\.db|cloudflare-access\.dpapi|credentials?(\..*)?)([\\/]|$)|(^|[\\/])Agent4?\.exe$|\.(bak|mdf|ndf|ldf|trn|bkp|db|sqlite3?|pfx|p12|pem|key|lic|license|dpapi|dmp|log|tmp|zip|rar|7z)$",RegexOptions.IgnoreCase|RegexOptions.CultureInvariant);
  }
  public static string SafePath(string root,string name){
   string rel=name.Replace('/','\\');
   if(String.IsNullOrEmpty(rel)||Path.IsPathRooted(rel)||Omit(rel))throw new IOException("Unsafe entry: "+name);
   foreach(string part in rel.Split('\\')){
    if(part.Length==0||part.EndsWith(".")||part.EndsWith(" ")||part.IndexOfAny(Path.GetInvalidFileNameChars())>=0||Regex.IsMatch(part,@"^(con|prn|aux|nul|com[0-9]|lpt[0-9])(\.|$)",RegexOptions.IgnoreCase))throw new IOException("Invalid file name: "+part);
   }
   string basePath=Path.GetFullPath(root).TrimEnd('\\')+"\\",p=Path.GetFullPath(Path.Combine(basePath,rel));
   if(!p.StartsWith(basePath,StringComparison.OrdinalIgnoreCase))throw new IOException("Path escaped");
   return p;
  }
  public static void Plain(string root){
   for(DirectoryInfo d=new DirectoryInfo(root);d!=null;d=d.Parent)
    if(d.Exists&&(d.Attributes&FileAttributes.ReparsePoint)!=0)throw new IOException("Linked directory: "+d.FullName);
  }
  static void CheckFile(string p){
   if((File.GetAttributes(p)&(FileAttributes.Directory|FileAttributes.ReparsePoint))!=0)throw new IOException("Expected regular file: "+p);
  }
  public static string Version(string path){
   CheckFile(path);
   var v=System.Diagnostics.FileVersionInfo.GetVersionInfo(path);
   if(String.IsNullOrWhiteSpace(v.FileVersion))throw new IOException("No file version: "+path);
   return String.Format("{0}.{1}.{2}.{3}",v.FileMajorPart,v.FileMinorPart,v.FileBuildPart,v.FilePrivatePart);
  }
  void Check(){if(stop)throw new OperationCanceledException("Cancelled");}
  void Walk(string root,string folder,List<string> files){
   foreach(string p in Directory.EnumerateFileSystemEntries(folder)){
    Check();string rel=p.Substring(root.Length);
    if(Omit(rel))continue;
    var a=File.GetAttributes(p);
    if((a&FileAttributes.ReparsePoint)!=0)throw new IOException("Linked entry: "+rel);
    if((a&FileAttributes.Directory)!=0)Walk(root,p,files);
    else {files.Add(rel);if(files.Count>50000)throw new IOException("Too many files");}
   }
  }
  const long Max=8589934592L;
  void Pump(Stream input,Stream output,long left,bool progress){
   byte[] buf=new byte[81920];long total=left;
   while(left>0){
    Check();int n=input.Read(buf,0,(int)Math.Min(left,buf.Length));
    if(n<=0)throw new EndOfStreamException("Transfer stopped");
    output.Write(buf,0,n);left-=n;
    if(progress)Percent=(int)((total-left)*80/total);
   }
  }
  public void Pack(string root,string path){
   root=Path.GetFullPath(root).TrimEnd('\\')+"\\";
   Plain(root);CheckFile(root+"Morabaa 7.exe");CheckFile(root+"ServerName.txt");
   if(Path.GetFullPath(path).StartsWith(root,StringComparison.OrdinalIgnoreCase))throw new IOException("Choose the program folder only");
   var list=new List<string>(); Walk(root,root,list);
   long size=0;int count=0;
   using(var file=new FileStream(path,FileMode.CreateNew,FileAccess.Write,FileShare.None))
   using(var zip=new ZipArchive(file,ZipArchiveMode.Create)){
    foreach(string rel in list){
     Check();CheckFile(root+rel);
     using(var src=File.OpenRead(root+rel)){
      size+=src.Length;if(size>Max)throw new IOException("Folder exceeds 8 GiB");
      using(var dst=zip.CreateEntry(rel.Replace('\\','/'),CompressionLevel.Fastest).Open())Pump(src,dst,src.Length,false);
     }
     Percent=++count*100/list.Count;Status="Packing "+count+" / "+list.Count;
    }
   }
  }
  public void Unpack(string path,string stage){
   Plain(stage);
   using(var file=File.OpenRead(path))
   using(var zip=new ZipArchive(file,ZipArchiveMode.Read)){
    if(zip.Entries.Count>50000)throw new IOException("Too many files");
    long size=0;int count=0;
    foreach(var entry in zip.Entries){
     string p=SafePath(stage,entry.FullName);
     if(entry.Length>Max-size)throw new IOException("Archive too large");size+=entry.Length;
     string parent=Path.GetDirectoryName(p);Plain(parent);Directory.CreateDirectory(parent);Plain(parent);
     using(var src=entry.Open())
     using(var dst=new FileStream(p,FileMode.CreateNew,FileAccess.Write,FileShare.None)){
      Pump(src,dst,entry.Length,false);if(src.ReadByte()!=-1)throw new IOException("Invalid entry size");
     }
     Percent=80+ ++count*19/zip.Entries.Count;
    }
   }
   CheckFile(Path.Combine(stage,"Morabaa 7.exe"));CheckFile(Path.Combine(stage,"ServerName.txt"));
  }
  void Run(Action action){
   var thread=new Thread(delegate(){try{action();}catch(Exception e){if(!stop)Error=e.GetBaseException().Message;}finally{stop=true;Code="";Number="";Finished=true;}});
   thread.IsBackground=true;thread.Start();
  }
  readonly List<TcpListener> links=new List<TcpListener>();
  readonly List<TcpClient> peers=new List<TcpClient>();
  int sentCount,failCount;
  void ServeOne(TcpListener endpoint,int prefix,string archive,X509Certificate2 cert,int sqlPort,string sqlName,string version,string hash,string secret,string number){
   try{
    var address=((IPEndPoint)endpoint.LocalEndpoint).Address;
    using(var file=File.OpenRead(archive)){
     while(!stop&&DateTime.UtcNow<Expires){
      if(!endpoint.Pending()){Thread.Sleep(180);continue;}
      using(var c=endpoint.AcceptTcpClient()){
       var peer=((IPEndPoint)c.Client.RemoteEndPoint).Address;
       if(!SameNet(address,peer,prefix))continue;
       lock(peers){if(stop)return;peers.Add(c);}
       try{
        c.ReceiveTimeout=8000;c.SendTimeout=15000;
        using(var tls=new SslStream(c.GetStream(),false)){
         tls.AuthenticateAsServer(cert,false,SslProtocols.Tls12,false);
         var reader=new BinaryReader(tls);byte[] auth=reader.ReadBytes(32);
         if(auth.Length!=32)continue;
         string supplied=Encoding.ASCII.GetString(auth);
         if(supplied!=secret && (Interlocked.CompareExchange(ref failCount,0,0)>=12||supplied!=number.PadRight(32,'0'))){
          if(Interlocked.Increment(ref failCount)>=12)Number="";
          Thread.Sleep(350);continue;
         }
         byte op=reader.ReadByte();if(op>1||stop||DateTime.UtcNow>=Expires)continue;
         var writer=new BinaryWriter(tls);
         writer.Write("M7-LINK-1");writer.Write(sqlName);writer.Write(sqlPort);writer.Write(version);
         writer.Write(file.Length);writer.Write(hash);writer.Flush();
         if(op==1){file.Position=0;Pump(file,tls,file.Length,true);tls.Flush();Interlocked.Increment(ref sentCount);Percent=100;}
        }
       }catch(IOException){}catch(AuthenticationException){}catch(SocketException){}
       finally{lock(peers){peers.Remove(c);}}
      }
     }
    }
   }catch(Exception e){if(!stop){Error=e.GetBaseException().Message;stop=true;}}
  }
  public void Serve(string ip,int prefix,string root,string archive,X509Certificate2 cert,int sqlPort,string sqlName,string[] routes){
   Run(delegate(){
    var workers=new List<Thread>();
    try{
     var addresses=new List<IPAddress>();var masks=new List<int>();
     foreach(string route in routes){
      string[] parts=route.Split('/');var addr=IPAddress.Parse(parts[0]);var bits=int.Parse(parts[1]);
      if(!Private(addr)||bits<8||bits>30||addresses.Contains(addr))throw new IOException("Invalid LAN address");
      addresses.Add(addr);masks.Add(bits);
     }
     if(addresses.Count==0||addresses[0].ToString()!=ip||masks[0]!=prefix)throw new IOException("Invalid primary address");
     string version=Version(Path.Combine(root,"Morabaa 7.exe"));
     Status="Preparing files";Pack(root,archive);
     byte[] secret=new byte[16];using(var rng=RandomNumberGenerator.Create())rng.GetBytes(secret);
     using(var file=File.OpenRead(archive)){
      string hash=Digest(file);Check();
      foreach(var address in addresses){
       var endpoint=new TcpListener(address,Port);
       endpoint.Start(6);links.Add(endpoint);
      }
      Expires=DateTime.UtcNow.AddHours(2);string number=MakeNumber();string identity=Pin(cert);
      var discovery=new Thread(new ThreadStart(delegate{Advertise(addresses,masks,identity);}));
      discovery.IsBackground=true;discovery.Start();
      for(int i=0;i<links.Count;i++){
       int index=i;
       var thread=new Thread(new ThreadStart(delegate{ServeOne(links[index],masks[index],archive,cert,sqlPort,sqlName,version,hash,Hex(secret),number);}));
       thread.IsBackground=true;workers.Add(thread);thread.Start();
      }
      Number=number;Code=ip+"/"+prefix+"-"+identity+"-"+Hex(secret);Percent=100;
      while(!stop&&DateTime.UtcNow<Expires){
       Status="Ready | Networks: "+links.Count+" | Sent: "+sentCount;Thread.Sleep(200);
      }
     }
    }finally{
     stop=true;
     foreach(var endpoint in links)endpoint.Stop();
     lock(peers){foreach(var c in peers)c.Close();}
     foreach(var worker in workers)worker.Join(1500);
     if(File.Exists(archive))File.Delete(archive);
    }
   });
  }
  public string SqlName,AppVersion;
  public int SqlPort;
  public void Receive(string code,string archive,string stage,bool infoOnly,string localIP){
   Run(delegate(){
    var m=Regex.Match(code,@"^([0-9.]+)/([0-9]{1,2})-([A-F0-9]{32})-([A-F0-9]{32})$");
    if(!m.Success)throw new IOException("Invalid pairing code");
    var target=IPAddress.Parse(m.Groups[1].Value);
    if(!Private(target))throw new IOException("LAN address required");
    Status="Connecting";
    using(var c=new TcpClient(AddressFamily.InterNetwork)){
     active=c;c.ReceiveTimeout=15000;c.SendTimeout=8000;
     c.Client.Bind(new IPEndPoint(IPAddress.Parse(localIP),0));
     if(!c.ConnectAsync(target,Port).Wait(10000))throw new TimeoutException("LAN connection timeout");
     using(var tls=new SslStream(c.GetStream(),false,delegate(object sender,X509Certificate cert,X509Chain chain,SslPolicyErrors errors){return cert!=null&&Pin(cert)==m.Groups[3].Value;})){
      tls.AuthenticateAsClient("morabaa-link",null,SslProtocols.Tls12,false);
      tls.Write(Encoding.ASCII.GetBytes(m.Groups[4].Value));tls.WriteByte((byte)(infoOnly?0:1));tls.Flush();
      var reader=new BinaryReader(tls);
      string hello;
      try{hello=reader.ReadString();}catch(EndOfStreamException){throw new IOException("Pairing rejected. Check the code or use the full code.");}
      if(hello!="M7-LINK-1")throw new IOException("Invalid session");
      SqlName=reader.ReadString();SqlPort=reader.ReadInt32();AppVersion=reader.ReadString();
      long size=reader.ReadInt64();string hash=reader.ReadString();
      if(size<1||size>Max||SqlPort<1||SqlPort>65535)throw new IOException("Invalid metadata");
      if(infoOnly){Percent=100;Result="OK";return;}
      Status="Downloading";
      using(var output=new FileStream(archive,FileMode.CreateNew,FileAccess.ReadWrite,FileShare.None)){
       Pump(tls,output,size,true);Status="Verifying SHA-256";output.Position=0;
       if(Digest(output)!=hash)throw new IOException("ZIP hash mismatch");
      }
     }
    }
    Check();Status="Extracting";Unpack(archive,stage);Check();
    if(Version(Path.Combine(stage,"Morabaa 7.exe"))!=AppVersion)throw new IOException("Version mismatch");
    Result="OK";Percent=100;
   });
  }
  public void Dispose(){stop=true;try{if(beacon!=null)beacon.Close();}catch{}try{if(active!=null)active.Close();}catch{}}
 }
}

'@
}}
function Get-LinkSql($folder) {
    $config=Join-Path $folder 'ServerName.txt'
    [MorabaaLinkV3.Session]::Plain($folder)
    $item=Get-Item -LiteralPath $config -Force
    if($item.Length -gt 1024 -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Invalid ServerName.txt'}
    $value=[IO.File]::ReadAllText($config).Trim()
    if([string]::IsNullOrWhiteSpace($value)){throw "ملف ServerName.txt فارغ. اكتب اسم سيرفر SQL الصحيح واحفظ الملف ثم أعد المحاولة. $config"}
    if($value -notmatch '^(?:tcp:)?(?<machine>[a-zA-Z0-9._-]+|\(local\))(?:\\(?<instance>[a-zA-Z0-9_$-]+))?(?:,(?<port>[0-9]{1,5}))?$'){throw 'راجع محتوى ServerName.txt'}
    [pscustomobject]@{Name=$value;Machine=$Matches.machine;Instance=$Matches.instance;Port=[int]$Matches.port}
}
function Get-LinkAddress([string]$machine){
    if($machine -in @('.','(local)','localhost')){$machine=$env:COMPUTERNAME}
    $ips=@([Net.Dns]::GetHostAddresses($machine)|Where-Object {[MorabaaLinkV3.Session]::Private($_)}|ForEach-Object IPAddressToString|Sort-Object -Unique)
    if(!$ips.Count){throw "تعذر تحديد عنوان محلي للسيرفر $machine"}
    $ips
}
function Test-LinkTcp($ip,[int]$port){
    $c=New-Object Net.Sockets.TcpClient
    try{return ($c.ConnectAsync([Net.IPAddress]::Parse($ip),$port).Wait(3500) -and $c.Connected)}catch{return $false}finally{$c.Dispose()}
}
function Get-LinkSqlBrowserPort($ip,$instance){
    if(!$instance){return 1433}
    $u=New-Object Net.Sockets.UdpClient
    try{
        $u.Client.ReceiveTimeout=2500;$u.Connect([Net.IPAddress]::Parse($ip),1434)
        $bytes=[byte[]](@(4)+[Text.Encoding]::ASCII.GetBytes($instance)+@(0))
        [void]$u.Send($bytes,$bytes.Length)
        $endpoint=[Net.IPEndPoint]::new([Net.IPAddress]::Any,0)
        $data=$u.Receive([ref]$endpoint)
        if($data.Length -gt 3 -and $data[0] -eq 5 -and [Text.Encoding]::ASCII.GetString($data,3,$data.Length-3) -match '(?:^|;)tcp;([0-9]{1,5});'){return [int]$Matches[1]}
        return 0
    }catch{return 0}finally{$u.Dispose()}
}
function Get-LinkNics {
    try{$physical=@(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object Status -eq 'Up')}catch{$physical=@()}
    if(!$physical.Count){
        foreach($a in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()){
            if($a.OperationalStatus -ne 'Up' -or $a.NetworkInterfaceType -notin @('Ethernet','Wireless80211')){continue}
            foreach($u in $a.GetIPProperties().UnicastAddresses){
                if($u.Address.AddressFamily -ne 'InterNetwork'){continue}
                $bits=($u.IPv4Mask.GetAddressBytes()|ForEach-Object {[Convert]::ToString($_,2).Replace('0','')}) -join ''
                $addr=$u.Address.IPAddressToString
                [pscustomobject]@{Index=$a.GetIPProperties().GetIPv4Properties().Index;Wired=$false;IP=$addr;Prefix=$bits.Length;Label="$($a.NetworkInterfaceType) | $($a.Name) | $addr/$($bits.Length) | read only"}
            }
        }
        return
    }
    foreach($adapter in $physical){
        $idx=$adapter.ifIndex
        $wired=([int]$adapter.InterfaceType -eq 6)
        $kind=if($wired){'Ethernet'}elseif([int]$adapter.InterfaceType -eq 71){'Wi-Fi'}else{'Other'}
        $addresses=@(Get-NetIPAddress -InterfaceIndex $idx -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object AddressState -eq 'Preferred')
        foreach($addr in $addresses){
            [pscustomobject]@{Index=$idx;Wired=$wired;IP=$addr.IPAddress;Prefix=[int]$addr.PrefixLength;Label="$kind | $($adapter.Name) | $($addr.IPAddress)/$($addr.PrefixLength) | $($addr.PrefixOrigin)"}
        }
    }
}
function Get-LinkPair([string]$value){
    if($value.Trim() -notmatch '^([0-9.]+)/([0-9]{1,2})-[0-9a-f]{32}-[0-9a-f]{32}$'){throw 'الصق رمز الربط كاملاً من الرئيسية'}
    $ip=[Net.IPAddress]::Parse($Matches[1]);$prefix=[int]$Matches[2]
    if(![MorabaaLinkV3.Session]::Private($ip) -or $prefix -lt 8 -or $prefix -gt 30){throw 'عنوان الشبكة غير صالح'}
    [pscustomobject]@{IP=$ip.IPAddressToString;Prefix=$prefix}
}
function Get-LinkMask([int]$prefix){
    if($prefix -lt 1 -or $prefix -gt 32){throw 'Invalid prefix'}
    return ((0..3|ForEach-Object {256-[int][Math]::Pow(2,8-[Math]::Max(0,[Math]::Min(8,($prefix-8*$_))))}) -join '.')
}
function Test-LinkHost($ip,$pair){
    $n=[Net.IPAddress]::Parse($ip)
    if(![MorabaaLinkV3.Session]::SameNet($n,$pair.IP,$pair.Prefix) -or $ip -eq $pair.IP){return $false}
    $bytes=$n.GetAddressBytes();[array]::Reverse($bytes)
    $mask=[long][Math]::Pow(2,32-$pair.Prefix)-1
    $part=([long][BitConverter]::ToUInt32($bytes,0) -band $mask)
    return ($part -ne 0 -and $part -ne $mask)
}
function Get-LinkSuggestion($nic,$pair){
    if(Test-LinkHost $nic.IP $pair){return $nic.IP}
    $b=([Net.IPAddress]::Parse($pair.IP)).GetAddressBytes()
    foreach($step in @(1,-1,2,-2)){
        $last=[int]$b[3]+$step
        if($last -lt 2 -or $last -gt 254){continue}
        $candidate=($b[0..2] -join '.')+'.'+$last
        if(Test-LinkHost $candidate $pair){return $candidate}
    }
    return ''
}
function Confirm-LinkChange($message){
    return ([Windows.Forms.MessageBox]::Show($window,$message,'تأكيد التغيير','YesNo','Warning','Button2') -eq 'Yes')
}
function Set-LinkFirewall {
    $profiles=@(Get-NetFirewallProfile -PolicyStore ActiveStore)
    $on=@($profiles | Where-Object Enabled -eq 'True' | ForEach-Object Name)
    if(!$on.Count){return 'الجدار مطفأ مسبقاً'}
    if(!(Confirm-LinkChange "إطفاء جدار حماية Windows بالكامل على هذه الرئيسية؟ يشمل Domain وPrivate وPublic ويستمر بعد انتهاء الربط. هذا يعرّض خدمات أخرى للشبكة. اختر لا للإبقاء عليه.")){return 'بقي الجدار بحالته السابقة'}
    $file=Join-Path $env:LOCALAPPDATA ('Morabaa-Firewall-'+[Guid]::NewGuid().ToString('N')+'.json')
    $profiles | Select-Object Name,Enabled | ConvertTo-Json | Set-Content -LiteralPath $file -Encoding UTF8
    try{
        Set-NetFirewallProfile -Profile Domain,Private,Public -Enabled False -ErrorAction Stop
        if(@(Get-NetFirewallProfile -PolicyStore ActiveStore | Where-Object Enabled -eq 'True').Count){throw 'تعذر تطبيق التغيير. راجع سياسة Windows'}
    }catch{Set-NetFirewallProfile -Profile $on -Enabled True -ErrorAction SilentlyContinue;throw}
    "تم إطفاء الجدار. سجل الحالة السابقة $file"
}
function Set-LinkEthernet($nic,$pair,$candidate,[switch]$Primary){
    if(!$nic.Wired){throw 'تغيير العنوان متاح للكيبل فقط'}
    $idx=[int]$nic.Index
    $adapter=Get-NetAdapter -InterfaceIndex $idx
    if([int]$adapter.InterfaceType -ne 6 -or $adapter.Status -ne 'Up'){throw 'راجع اختيار كارت الكيبل'}
    $candidate=([Net.IPAddress]::Parse($candidate)).IPAddressToString
    if($Primary){
        if($nic.IP -notlike '169.254.*' -or ![MorabaaLinkV3.Session]::Private($candidate)){throw 'فقط لكيبل مباشر بلا عنوان مضبوط'}
        $pair=[pscustomobject]@{IP='0.0.0.0';Prefix=24}
        if(@(Get-LinkNics|Where-Object {$_.Index -ne $idx -and [MorabaaLinkV3.Session]::SameNet($_.IP,$candidate,[Math]::Min(24,[int]$_.Prefix))}).Count){throw 'النطاق يتداخل مع اتصال آخر'}
    }
    if(!(Test-LinkHost $candidate $pair)){throw 'اختر عنواناً صالحاً ضمن الشبكة'}
    $current=@(Get-NetIPAddress -InterfaceIndex $idx -AddressFamily IPv4)
    $routes=@(Get-NetRoute -InterfaceIndex $idx -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue)
    if($current.Count -ne 1 -or $current[0].IPAddress -ne $nic.IP -or $routes.Count -gt 1){throw 'إعدادات الشبكة متعددة أو تغيّرت. راجعها يدوياً'}
    if($Primary -and $routes.Count){throw 'كارت الشبكة عنده بوابة. لا تغيّر عنوانه من هنا.'}
    $old=$current[0];$dhcp=(Get-NetIPInterface -InterfaceIndex $idx -AddressFamily IPv4).Dhcp -eq 'Enabled'
    if(!$dhcp -and $candidate -eq $old.IPAddress -and $old.PrefixLength -eq $pair.Prefix){return 'العنوان ثابت ومتطابق'}
    $gateway='none'
    if($routes.Count){
        $gateway=([Net.IPAddress]::Parse($routes[0].NextHop)).IPAddressToString
        if(![MorabaaLinkV3.Session]::SameNet($gateway,$candidate,$pair.Prefix) -or $gateway -eq $candidate){throw 'البوابة الحالية خارج النطاق أو تتعارض مع العنوان. راجع مسؤول الشبكة'}
    }
    if($candidate -ne $old.IPAddress){
        $ping=New-Object Net.NetworkInformation.Ping
        try{if($ping.Send($candidate,800).Status -eq 'Success'){throw 'العنوان مستخدم'}}finally{$ping.Dispose()}
        if(Get-NetNeighbor -IPAddress $candidate -ErrorAction SilentlyContinue|Where-Object State -in @('Reachable','Stale','Permanent','Delay','Probe')){throw 'العنوان موجود بجدول الشبكة'}
    }
    $dns=@((Get-DnsClientServerAddress -InterfaceIndex $idx -AddressFamily IPv4).ServerAddresses | Where-Object {$_} | ForEach-Object {([Net.IPAddress]::Parse($_)).IPAddressToString})
    $key='HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\'+([guid]$adapter.InterfaceGuid).ToString('B')
    $manualDns=(Get-ItemProperty -LiteralPath $key -Name NameServer -ErrorAction SilentlyContinue).NameServer
    if($manualDns -and !$dns.Count){throw 'تعذر حفظ إعدادات DNS'}
    if(!(Confirm-LinkChange "تثبيت عنوان Ethernet من $($old.IPAddress) إلى $candidate/$($pair.Prefix) والبوابة $gateway ؟ تأكد من حجزه أو استثنائه من DHCP. قد ينقطع AnyDesk. سترجع الإعدادات خلال 90 ثانية إذا لم تؤكد الاتصال. لا تعد تشغيل الجهاز.")){return 'لم تتغير الشبكة'}
    $backup=Join-Path $env:LOCALAPPDATA ('Morabaa-IP-'+[guid]::NewGuid().ToString('N')+'.json')
    @{Index=$idx;Guid=$adapter.InterfaceGuid;IP=$old.IPAddress;Prefix=$old.PrefixLength;Dhcp=$dhcp;Gateway=$gateway;Dns=$dns;ManualDns=[bool]$manualDns} | ConvertTo-Json | Set-Content -LiteralPath $backup -Encoding UTF8
    $undo=if($dhcp){"interface ipv4 set address name=$idx source=dhcp"}else{"interface ipv4 set address name=$idx source=static address=$($old.IPAddress) mask=$(Get-LinkMask $old.PrefixLength) gateway=$gateway"}
    $restoreDns=if($manualDns){"Get-DnsClientServerAddress -InterfaceIndex $idx -AddressFamily IPv4 | Set-DnsClientServerAddress -ServerAddresses @('"+($dns -join "','")+"')"}else{"Get-DnsClientServerAddress -InterfaceIndex $idx -AddressFamily IPv4 | Set-DnsClientServerAddress -ResetServerAddresses"}
    $id='Local\MorabaaIP'+[guid]::NewGuid().ToString('N')
    $saved=[Threading.EventWaitHandle]::new($false,'ManualReset',$id)
    $ready=[Threading.EventWaitHandle]::new($false,'ManualReset',($id+'Ready'))
    try{
        $watch='$ErrorActionPreference="Stop";$task=[Threading.EventWaitHandle]::OpenExisting("'+$id+'");$ready=[Threading.EventWaitHandle]::OpenExisting("'+$id+'Ready");[void]$ready.Set();if(!$task.WaitOne(90000)){& "$env:SystemRoot\System32\netsh.exe" '+$undo+';'+$restoreDns+'}'
        $watcher=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -WindowStyle Hidden -ArgumentList @('-NoProfile','-NonInteractive','-Command',('"'+$watch.Replace('"','\"')+'"')) -PassThru
        if(!$ready.WaitOne(8000) -or $watcher.HasExited){throw 'لم يبدأ مؤقت الاسترجاع، لم يتغير العنوان'}
        $timer=[Diagnostics.Stopwatch]::StartNew()
        & "$env:SystemRoot\System32\netsh.exe" interface ipv4 set address "name=$idx" source=static "address=$candidate" "mask=$(Get-LinkMask $pair.Prefix)" "gateway=$gateway" | Out-Null
        if($LASTEXITCODE){throw 'تعذر تثبيت العنوان. انتظر الاسترجاع'}
        if($dns.Count){Get-DnsClientServerAddress -InterfaceIndex $idx -AddressFamily IPv4 | Set-DnsClientServerAddress -ServerAddresses $dns}
        Start-Sleep -Seconds 3
        if(!(Get-NetIPAddress -InterfaceIndex $idx -IPAddress $candidate -AddressState Preferred -ErrorAction SilentlyContinue) -or (!$Primary -and !(Test-LinkTcp $pair.IP 18767))){throw 'فشل الاتصال بالرئيسية. انتظر الاسترجاع خلال 90 ثانية'}
        if((Confirm-LinkChange "هل ما زال AnyDesk يعمل وتريد الاحتفاظ بالعنوان $candidate ؟ أكّد قبل مرور 90 ثانية.") -and $timer.Elapsed.TotalSeconds -lt 85 -and !$watcher.HasExited){
            [void]$saved.Set();return "تم تثبيت العنوان. النسخة السابقة $backup"
        }
        return "لم يتم التأكيد بوقته. انتظر رجوع الشبكة خلال 90 ثانية. النسخة $backup"
    }finally{$ready.Dispose();$saved.Dispose()}
}

function Get-LinkDestination($text){
    if($text -notmatch '^[a-zA-Z]:\\' -or $text.Substring(2) -match '[:*?<>|"]'){throw 'اختر مجلداً محلياً صالحاً'}
    $dest=[IO.Path]::GetFullPath($text).TrimEnd('\')
    $parent=[IO.Path]::GetDirectoryName($dest)
    if(!$parent -or !(Test-Path -LiteralPath $parent -PathType Container)){throw 'اختر مجلداً جديداً داخل مسار موجود'}
    [MorabaaLinkV3.Session]::Plain($dest)
    if(Test-Path -LiteralPath $dest){throw 'مسار التنصيب موجود. اختر اسماً جديداً أو استخدم تحديث الفرعية'}
    if([IO.Path]::GetFileName($dest) -match '[. ]$'){throw 'راجع اسم المجلد'}
    return $dest
}
function Write-LinkLog([string]$line){$report.AppendText($line+[Environment]::NewLine);$report.ScrollToCaret();$window.Refresh()}
function Get-NamedLinkSql([string]$name){
    if($name -notmatch '^([A-Za-z0-9_][A-Za-z0-9_-]{0,62})\\([a-zA-Z0-9_$-]{1,16})$' -or $Matches[1] -eq 'localhost'){
        throw 'اكتب اسم الحاسبة واسم المحرك في ServerName.txt مثل MAIN\SQL19، بدون عنوان IP أو رقم منفذ.'
    }
    $literal=$null
    if([Net.IPAddress]::TryParse($Matches[1],[ref]$literal)){throw 'استخدم اسم الحاسبة فقط'}
    [pscustomobject]@{Name=$name;Machine=$Matches[1];Instance=$Matches[2];Port=0}
}
function Assert-HostDatabase($sql){
    if($sql.Machine -ine $env:COMPUTERNAME){throw 'اسم الحاسبة في ServerName.txt لا يطابق هذه الرئيسية.'}
    $tokens=$null;$errors=$null
    $ast=[Management.Automation.Language.Parser]::ParseFile($EnginePath,[ref]$tokens,[ref]$errors)
    if($errors.Count){throw 'Cannot parse engine.'}
    $helpers=@('Test-MorabaaDatabase','Get-LocalSqlPasswordPath','Get-LocalSqlPassword','Get-LaunchSqlPassword')
    $functions=$ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -in $helpers},$false)
    if($functions.Count -ne $helpers.Count){throw 'Missing SQL verification functions.'}
    foreach($fn in $functions){. ([scriptblock]::Create($fn.Extent.Text))}
    $result=Test-MorabaaDatabase $sql.Name $null
    foreach($source in 'launch','local','manual'){
        if($result -ne -1){break}
        $key=switch($source){
            'launch'{Get-LaunchSqlPassword}
            'local'{Get-LocalSqlPassword $sql.Name}
            'manual'{New-InputDialog 'SQL' 'تعذر الدخول تلقائياً. أدخل كلمة مرور SQL لفحص قاعدة المربع على الرئيسية.' $true}
        }
        if($key){try{$result=Test-MorabaaDatabase $sql.Name $key}finally{$key.Dispose()}}
    }
    if($result -ne 1){throw 'لم يتم تأكيد توفر MorabaaDB على المحرك المحدد. راجع تشغيل SQL وصلاحيات الدخول.'}
    Write-LinkLog "MorabaaDB   |   $($sql.Name)   |   ONLINE"
}
function Assert-LinkEndpoint($sql,$ip,[int]$port){
    $resolved=@(Get-LinkAddress $sql.Machine)
    if($ip -notin $resolved){throw "اسم $($sql.Machine) لا يشير إلى عنوان الرئيسية $ip. راجع الشبكة وحل الاسم. لم يتغير الملف."}
    $discovered=Get-LinkSqlBrowserPort $ip $sql.Instance
    if(!$discovered){throw "تعذر العثور على المحرك $($sql.Instance) بالاسم. تحقق من SQL Server Browser على الرئيسية."}
    if($port -and $port -ne $discovered){throw 'المحرك المكتشف لا يطابق منفذ الرئيسية. أعد تجهيز المشاركة.'}
    if(!(Test-LinkTcp $ip $discovered)){throw 'تعذر الوصول إلى محرك SQL عبر الشبكة المختارة.'}
    Write-LinkLog "اتصال الشبكة بالمحرك $($sql.Name) متاح."
}
function Repair-LinkTarget($folder,[string]$serverName){
    $named=Get-NamedLinkSql $serverName
    $file=Join-Path $folder 'ServerName.txt'
    $save=$file+'.'+[guid]::NewGuid().ToString('N')+'.bak'
    $temp=$file+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    try{
        [IO.File]::WriteAllText($temp,$named.Name,[Text.Encoding]::ASCII)
        [IO.File]::Replace($temp,$file,$save)
    }finally{if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)}}
    return $save
}
function Invoke-LinkDiagnosis {
    $dir=$directoryBox.Text.Trim()
    $sql=Get-LinkSql $dir
    $ver=[MorabaaLinkV3.Session]::Version((Join-Path $dir 'Morabaa 7.exe'))
    Write-LinkLog "Morabaa 7   $ver   |   SQL   $($sql.Name)"
    $pair=$null
    if($codeBox.Text.Trim()){
        $stateL.Resolved=Resolve-LinkNumber
        $pair=Get-LinkPair $stateL.Resolved
        $ip=$pair.IP
    }else{
        $resolved=@(Get-LinkAddress $sql.Machine)
        if($resolved.Count -ne 1){throw 'أكثر من عنوان. الصق رمز الربط من الرئيسية المحددة'}
        $ip=$resolved[0]
    }
    Write-LinkLog "IPv4   $ip"
    if($pair){Start-LinkReceive $true;return}
    $named=Get-NamedLinkSql $sql.Name
    Assert-LinkEndpoint $named $ip 0
    Write-LinkLog 'لم يتغير ملف السيرفر. لفحص تطابق الإصدار استخدم رمز الرئيسية.'
    $track.Value=100
}
function Get-LinkId {
    return ('Local\MorabaaPairV2_'+[Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
}
function Read-LinkHost {
    $map=$null;$view=$null
    try{
        $map=[IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting((Get-LinkId),[IO.MemoryMappedFiles.MemoryMappedFileRights]::Read)
        $view=$map.CreateViewAccessor(0,65536,[IO.MemoryMappedFiles.MemoryMappedFileAccess]::Read)
        $size=$view.ReadInt32(0)
        if($size -lt 1 -or $size -gt 65532){return}
        $bytes=[byte[]]::new($size)
        $null=$view.ReadArray(4,$bytes,0,$size)
        $secure=ConvertTo-SecureString ([Text.Encoding]::ASCII.GetString($bytes))
        try{$info=[Net.NetworkCredential]::new('',$secure).Password | ConvertFrom-Json}finally{$secure.Dispose()}
        if($info.End -and [DateTime]::UtcNow.Ticks -ge [long]$info.End){return}
        return $info
    }catch{return}finally{if($view){$view.Dispose()};if($map){$map.Dispose()}}
}
function Invoke-LinkHost($cfg) {
    $ErrorActionPreference='Stop'
    $id=Get-LinkId
    $map=[IO.MemoryMappedFiles.MemoryMappedFile]::CreateNew($id,65536)
    $view=$map.CreateViewAccessor()
    $signal=[Threading.EventWaitHandle]::new($false,'ManualReset',($id+'_stop'))
    $job=$null;$cert=$null;$archive=$null
    if(!$cfg.Routes){$cfg|Add-Member -NotePropertyName Routes -NotePropertyValue @("$($cfg.IP)/$($cfg.Prefix)")}
    $data=@{Routes=$cfg.Routes;IP=$cfg.IP;Root=$cfg.Root;Port=$cfg.Port;Status='Preparing';Code='';Number='';End=0;Percent=0;Error='';Owner=$PID}
    function Publish-LinkState {
        $secure=ConvertTo-SecureString ($data|ConvertTo-Json -Compress) -AsPlainText -Force
        try{$bytes=[Text.Encoding]::ASCII.GetBytes((ConvertFrom-SecureString $secure))}finally{$secure.Dispose()}
        $view.Write(0,[int]0)
        $view.WriteArray(4,$bytes,0,$bytes.Length)
        $view.Write(0,[int]$bytes.Length)
    }
    try{
        Publish-LinkState
        Initialize-LinkType
        $rsa=[Security.Cryptography.RSA]::Create(2048)
        try{
            $req=[Security.Cryptography.X509Certificates.CertificateRequest]::new('CN=morabaa-link',$rsa,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)
            $tmp=$req.CreateSelfSigned([DateTimeOffset]::Now.AddMinutes(-5),[DateTimeOffset]::Now.AddHours(3))
            try{$cert=[Security.Cryptography.X509Certificates.X509Certificate2]::new($tmp.Export([Security.Cryptography.X509Certificates.X509ContentType]::Pfx))}finally{$tmp.Dispose()}
        }finally{$rsa.Dispose()}
        $archive=Join-Path ([IO.Path]::GetTempPath()) ('MorabaaLink_'+[guid]::NewGuid().ToString('N')+'.zip')
        $job=[MorabaaLinkV3.Session]::new()
        $job.Serve($cfg.IP,$cfg.Prefix,$cfg.Root,$archive,$cert,$cfg.Port,$cfg.Sql,[string[]]$cfg.Routes)
        $limit=[DateTime]::UtcNow.AddMinutes(30)
        $last=''
        while(!$signal.WaitOne(250)){
            if($job.Finished){if($job.Error){throw $job.Error};break}
            if($job.Code){$limit=$job.Expires;$data.End=$limit.Ticks}
            if([DateTime]::UtcNow -ge $limit){break}
            $data.Code=$job.Code;$data.Number=$job.Number;$data.Status=$job.Status;$data.Percent=$job.Percent
            $current=$data.Status+'|'+$data.Code+'|'+$data.Number+'|'+$data.Percent
            if($last -ne $current){Publish-LinkState;$last=$current}
        }
    }catch{
        if($job){$job.Dispose()}
        $data.Code='';$data.Number='';$data.Error=$_.Exception.Message
        Publish-LinkState
        [void]$signal.WaitOne(5000)
    }finally{
        if($job){
            $job.Dispose()
            for($i=0;$i -lt 100 -and !$job.Finished;$i++){Start-Sleep -Milliseconds 50}
        }
        if($cert){$cert.Dispose()}
        if($archive -and [IO.File]::Exists($archive)){try{[IO.File]::Delete($archive)}catch{}}
        $signal.Dispose();$view.Dispose();$map.Dispose()
    }
}
function Start-DetachedLink($cfg){
    $code=''
    foreach($name in 'Get-LinkId','Initialize-LinkType','Invoke-LinkHost'){
        $code+='function '+$name+' {'+[Environment]::NewLine+(Get-Command $name -CommandType Function).Definition+[Environment]::NewLine+'}'+[Environment]::NewLine
    }
    $payload=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($cfg|ConvertTo-Json -Compress)))
    $code+="Invoke-LinkHost ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$payload')) | ConvertFrom-Json)"
    $si=[Diagnostics.ProcessStartInfo]::new((Join-Path $PSHOME 'powershell.exe'))
    $si.UseShellExecute=$false;$si.CreateNoWindow=$true;$si.WindowStyle='Hidden';$si.RedirectStandardInput=$true
    $si.EnvironmentVariables.Remove('MORABAA_SQL_PASSWORD')
    $si.Arguments='-NoProfile -NonInteractive -Command "& ([scriptblock]::Create([Console]::In.ReadToEnd()))"'
    $child=[Diagnostics.Process]::Start($si)
    try{$child.StandardInput.Write($code);$child.StandardInput.Close();return $child.Id}finally{$child.Dispose()}
}
function Stop-LinkHost {
    $signal=[Threading.EventWaitHandle]::OpenExisting((Get-LinkId)+'_stop')
    try{[void]$signal.Set()}finally{$signal.Dispose()}
}
function Show-ActiveLink($live){
    if($live.Error){throw $live.Error}
    if(!$stateL.Running){
        $stateL.Running=$true
        $stateL.Stopping=$false
        $stateL.Worker=$live.Owner
        $stateL.Misses=0
        $directoryBox.Text=$live.Root
        $nicBox.SelectedIndex=-1
        for($k=0;$k -lt $nics.Count;$k++){if($nics[$k].IP -eq $live.IP){$nicBox.SelectedIndex=$k;break}}
        Set-LinkBusy $true
    }
    $stateL.Misses=0
    $track.Value=[int]$live.Percent
    $statusL.Text=$live.Status
    if($live.Code){
        if(!$stateL.HasCode){
            $stateL.HasCode=$true
            $nicBox.Enabled=[bool]$live.Routes
            if($live.Routes){Write-LinkLog ('عناوين المشاركة   '+($live.Routes -join ' | ')); Write-LinkLog 'لنسخ الرمز الكامل اختر الكارت المناسب من القائمة.'}
            Write-LinkLog "الرئيسية $($live.IP)    |    بصمة التحقق  $(($live.Code -split '-')[1].Substring(0,12))"
            Write-LinkLog 'قارن البصمة على الفرعية قبل الموافقة. تقدر تغلق النافذة والتيرمنل وتبقى المشاركة شغالة.'
        }
        $stateL.Full=$live.Code
        if($live.Routes -and $nicBox.SelectedIndex -ge 0){
            $choice=$nics[$nicBox.SelectedIndex]
            $route="$($choice.IP)/$($choice.Prefix)"
            if($live.Routes -contains $route){$stateL.Full=$route+'-'+($live.Code -split '-',2)[1]}else{$stateL.Full=''}
        }
        $fullCopy.Enabled=[bool]$stateL.Full
        $clipButton.Enabled=[bool]$live.Number
        $codeBox.Text=$live.Number
        $mins=[math]::Max(0,[math]::Ceiling(([long]$live.End-[DateTime]::UtcNow.Ticks)/600000000.0))
        $statusL.Text="الوقت المتبقي $mins دقيقة    |    $($live.Status)"
        if(!$live.Number){$statusL.Text='توقف الرمز الرقمي بعد محاولات خاطئة. استخدم الرمز الكامل أو أوقف الجلسة.'}
    }
}
function Resolve-LinkNumber {
    $value=$codeBox.Text.Trim()
    if($value -notmatch '^[0-9]{8}$'){
        $pair=Get-LinkPair $value
        $selected=$nicBox.SelectedIndex
        if($selected -lt 0 -or !(Test-LinkHost $nics[$selected].IP $pair)){
            for($idx=0;$idx -lt $nics.Count;$idx++){
                if(Test-LinkHost $nics[$idx].IP $pair){$nicBox.SelectedIndex=$idx;break}
            }
        }
        return $value
    }
    $statusL.Text='جاري البحث عن الرئيسية على الشبكة المحلية...'
    $window.Refresh()
    $indices=@($nicBox.SelectedIndex)+@(0..($nics.Count-1) | Where-Object {$_ -ne $nicBox.SelectedIndex})
    foreach($idx in $indices){
        if($idx -lt 0){continue}
        $local=$nics[$idx].IP
        if(![MorabaaLinkV3.Session]::Private($local)){continue}
        try{$found=@([MorabaaLinkV3.Session]::Discover($local))}catch{continue}
        foreach($item in $found){
            $pin=($item -split '-')[1].Substring(0,12)
            $address=($item -split '/')[0]
            if($address -in $nics.IP){continue}
            if(Confirm-LinkChange "عنوان الرئيسية $address     بصمة التحقق $pin  — هل تطابق البصمة المعروضة على الرئيسية؟ وافق فقط عند التطابق."){
                $nicBox.SelectedIndex=$idx
                return $item+'-'+$value.PadRight(32,'0')
            }
        }
    }
    throw 'لم يتم تأكيد الرئيسية. من الرئيسية اختر نسخ الرمز الكامل والصقه هنا بدل الرقم.'
}
function Start-LinkServe {
    $live=Read-LinkHost
    if($live){Show-ActiveLink $live;return}
    $nic=$nics[$nicBox.SelectedIndex]
    $root=[IO.Path]::GetFullPath($directoryBox.Text.Trim())
    if($root.TrimEnd('\') -eq [IO.Path]::GetPathRoot($root).TrimEnd('\')){throw 'اختر مجلد البرنامج فقط'}
    $sql=Get-NamedLinkSql (Get-LinkSql $root).Name
    $ver=[MorabaaLinkV3.Session]::Version((Join-Path $root 'Morabaa 7.exe'))
    Assert-HostDatabase $sql
    $routes=@()
    $port=0
    foreach($card in @($nic)+@($nics | Where-Object {$_.IP -ne $nic.IP})){
        if($card.Label -notmatch '^(Ethernet|Wi-Fi|Wireless80211) ' -or $card.Label -like '*read only' -and $card.IP -ne $nic.IP){continue}
        if(![MorabaaLinkV3.Session]::Private($card.IP) -or $card.Prefix -notin 8..30){continue}
        $p=Get-LinkSqlBrowserPort $card.IP $sql.Instance
        if(!$p -or !(Test-LinkTcp $card.IP $p) -or ($port -and $port -ne $p)){
            Write-LinkLog "لم تُفعّل المشاركة على $($card.IP). راجع TCP و SQL Server Browser."
            continue
        }
        $port=$p
        $routes+="$($card.IP)/$($card.Prefix)"
        Write-LinkLog $card.Label
    }
    if(!$routes.Count){throw 'لا يوجد اتصال مناسب. راجع كارت الشبكة وتشغيل SQL Server Browser و TCP على الرئيسية.'}
    $first=$routes[0].Split('/')
    $summary=$routes -join '   |   '
    if(!(Confirm-LinkChange "مشاركة ملفات المربع ساعتين على العناوين التالية؟ $summary . وافق فقط إذا كانت كل الشبكات موثوقة وبعد مراجعة الملفات الخاصة والتراخيص. يتم استثناء Agent والكاش وقواعد البيانات والنسخ الاحتياطية المعروفة.")){return}
    if($fireCheck.Checked){Write-LinkLog (Set-LinkFirewall)}
    $stateL.Worker=Start-DetachedLink @{IP=$first[0];Prefix=[int]$first[1];Routes=$routes;Root=$root;Port=$port;Sql=$sql.Name}
    $stateL.Running=$true
    $stateL.Misses=0
    $statusL.Text='جاري تجهيز المشاركة بالخلفية...'
}
function Start-LinkReceive([bool]$infoOnly){
    if(!$infoOnly){$stateL.Resolved=Resolve-LinkNumber}
    $pair=Get-LinkPair $stateL.Resolved
    $nic=$nics[$nicBox.SelectedIndex]
    if($nic.IP -eq $pair.IP){throw 'هذا عنوان الرئيسية نفسها. افتح الربط على الفرعية'}
    if(![MorabaaLinkV3.Session]::SameNet($nic.IP,$pair.IP,$pair.Prefix)){throw 'كارت الشبكة المختار خارج نطاق الرئيسية. راجع عنوان الكيبل أو اختيار الشبكة'}
    if(!$infoOnly){
        $stateL.Dest=Get-LinkDestination $directoryBox.Text.Trim()
        $parent=[IO.Path]::GetDirectoryName($stateL.Dest)
        $stateL.Stage=Join-Path $parent ('MorabaaStage_'+[guid]::NewGuid().ToString('N'))
        [void](New-Item -Path $stateL.Stage -ItemType Directory -ErrorAction Stop)
        $stateL.Archive=$stateL.Stage+'.zip'
    }
    $stateL.Job=[MorabaaLinkV3.Session]::new()
    $stateL.Info=$infoOnly
    $stateL.Job.Receive($stateL.Resolved.Trim().ToUpperInvariant(),$stateL.Archive,$stateL.Stage,$infoOnly,$nic.IP)
    $stateL.Running=$true
}
function Complete-LinkReceive {
    $job=$stateL.Job
    $pair=Get-LinkPair $stateL.Resolved
    $ip=$pair.IP;$port=$job.SqlPort
    $folder=if($stateL.Info){$directoryBox.Text.Trim()}else{$stateL.Stage}
    $sql=Get-LinkSql $folder
    if(!$stateL.Info -and $job.SqlName -ne $sql.Name){throw 'تغيّر ServerName.txt أثناء التجهيز. أعد تجهيز الرئيسية'}
    Write-LinkLog "Main   $ip   |   SQL $($job.SqlName)   |   Morabaa $($job.AppVersion)"
    $localVer=[MorabaaLinkV3.Session]::Version((Join-Path $folder 'Morabaa 7.exe'))
    if($localVer -ne $job.AppVersion){
        Write-LinkLog "إصدار الفرعية $localVer يختلف عن الرئيسية. راجع التحديث ولا ترجع لإصدار أقدم."
        if(!$stateL.Info){throw 'Version mismatch'}
    }
    $named=Get-NamedLinkSql $job.SqlName
    Assert-LinkEndpoint $named $ip $port
    if($stateL.Info -and $sql.Name -ine $named.Name){
        if(!(Confirm-LinkChange "تغيير اسم السيرفر من $($sql.Name) إلى $($named.Name) وحفظ نسخة من الملف القديم؟")){throw 'لم يتغير الملف.'}
        $backupPath=Repair-LinkTarget $folder $named.Name
        Write-LinkLog ('نسخة الإعداد السابق  '+[IO.Path]::GetFileName($backupPath))
    }
    if($stateL.Info){Write-LinkLog 'اكتمل فحص اسم المحرك والاتصال. تأكد من تسجيل الدخول داخل البرنامج.';return}
    $dest=Get-LinkDestination $stateL.Dest
    [IO.Directory]::Move($stateL.Stage,$dest)
    $stateL.Stage=''
    $exe=Join-Path $dest 'Morabaa 7.exe'
    Write-LinkLog "تم تثبيت الملفات في $dest"
    $note='تم تنصيب الفرعية مع اسم السيرفر الأصلي وفحص اتصال الشبكة. تأكّد من تسجيل الدخول داخل المربع.'
    if($shortcutCheck.Checked){
        try{
            $desktop=[Environment]::GetFolderPath('DesktopDirectory')
            $link=Join-Path $desktop 'Morabaa 7.lnk'
            if(Test-Path -LiteralPath $link){$link=Join-Path $desktop ('Morabaa 7 - '+[guid]::NewGuid().ToString('N').Substring(0,6)+'.lnk')}
            $shortcut=(New-Object -ComObject WScript.Shell).CreateShortcut($link)
            $shortcut.TargetPath=$exe;$shortcut.WorkingDirectory=$dest;$shortcut.Save()
        }catch{$note+=' تعذر إنشاء الاختصار.';Write-LinkLog $_.Exception.Message}
    }
    if($runCheck.Checked){
        try{
            $launch=[Diagnostics.ProcessStartInfo]::new($exe)
            $launch.WorkingDirectory=$dest;$launch.UseShellExecute=$false
            $launch.EnvironmentVariables.Remove('MORABAA_SQL_PASSWORD')
            [void][Diagnostics.Process]::Start($launch)
        }catch{$note+=' تعذر فتح البرنامج.';Write-LinkLog $_.Exception.Message}
    }
    [void][Windows.Forms.MessageBox]::Show($window,$note,'المربع','OK','Information')
}
function Clear-LinkSession {
    if($stateL.Job){$stateL.Job.Dispose();$stateL.Job=$null}
    if($stateL.Cert){
        $stateL.Cert.Dispose();$stateL.Cert=$null
    }
    if($stateL.Stage -and [IO.Directory]::Exists($stateL.Stage)){
        $d=[IO.DirectoryInfo]::new($stateL.Stage)
        if($d.Name -match '^MorabaaStage_[a-f0-9]{32}$' -and $d.Parent.FullName -eq [IO.Path]::GetDirectoryName($stateL.Dest) -and !($d.Attributes -band [IO.FileAttributes]::ReparsePoint)){
            try{[IO.Directory]::Delete($d.FullName,$true)}catch{Write-LinkLog "راجع مجلد التجهيز $d"}
        }
    }
    if($stateL.Archive -and [IO.File]::Exists($stateL.Archive)){
        try{[IO.File]::Delete($stateL.Archive)}catch{Write-LinkLog "راجع الملف المؤقت $($stateL.Archive)"}
    }
    $stateL.Stage='';$stateL.Archive='';$stateL.Running=$false
    if($mode -eq 'Main'){$codeBox.Clear()}
}
function Show-LinkWindow([string]$mode,[switch]$Preview){
    $window=New-Object Windows.Forms.Form
    $window.ClientSize=[Drawing.Size]::new(700,588);$window.FormBorderStyle='FixedDialog';$window.StartPosition='CenterParent'
    $window.BackColor=$canvas;$window.Font=$font;$window.MaximizeBox=$false;$window.AutoScaleMode='None'
    $caption=@{Main='تجهيز الرئيسية';Branch='تنصيب وربط فرعية';Check='تشخيص وإصلاح الربط'}[$mode]
    $window.Text="Morabaa 7  |  $caption"
    $stateL=@{HasCode=$false;Full='';Resolved='';Worker=0;Misses=0;Running=$false;Job=$null;Cert=$null;Stage='';Archive='';Info=$false;Dest='';Stopping=$false}
    $title=New-Label $window $caption 22 12 656 35 16 $true
    $title.ForeColor=[MorabaaUiDarkV3.DrawUtil]::Green
    $hint=@{Main='رمز واحد للشبكات المتاحة لمدة ساعتين. راجع عناوين المشاركة قبل الموافقة.';Branch='أدخل رقم الرئيسية أو الصق الرمز الكامل. اختر مجلداً جديداً غير موجود.';Check='حدد مجلد الفرعية. الرمز اختياري لفحص الإصدار وإصلاح اسم السيرفر.'}[$mode]
    $null=New-Label $window $hint 22 47 656 28 10
    function New-LinkField($x,$y,$w){
        $box=New-Object Windows.Forms.TextBox;$box.SetBounds($x,$y,$w,30);$box.BackColor=$surface;$box.ForeColor=$ink;$box.BorderStyle='FixedSingle';$box.Font=$font;$window.Controls.Add($box);return $box
    }
    function New-LinkCheck($label,$x,$width,$checked){
        $box=New-Object Windows.Forms.CheckBox;$box.Text=$label;$box.RightToLeft='Yes';$box.SetBounds($x,295,$width,30);$box.ForeColor=$ink;$box.Checked=$checked;$window.Controls.Add($box);return $box
    }
    $null=New-Label $window 'مسار البرنامج' 405 78 273 22 10 $true
    $directoryBox=New-LinkField 164 104 514
    $choose=New-Button $window 'اختيار المسار' 22 99 130 34 $secondary
    $choose.Add_Click({
        $picker=New-Object Windows.Forms.FolderBrowserDialog
        try{if($picker.ShowDialog($window) -eq 'OK'){
            $directoryBox.Text=if($mode -eq 'Branch'){Join-Path $picker.SelectedPath 'Morabaa7'}else{$picker.SelectedPath}
        }}finally{$picker.Dispose()}
    })
    if($mode -eq 'Branch'){$directoryBox.Text=if(Test-Path -LiteralPath 'D:\' -PathType Container){'D:\Morabaa7'}else{'C:\Morabaa7'}}
    else{
        $directoryBox.Text=$pathBox.Text
        if(!$Preview -and !$directoryBox.Text){$paths=@(Get-LiveMorabaaPaths);if($paths.Count -eq 1){$directoryBox.Text=[IO.Path]::GetDirectoryName($paths[0])}}
    }
    $null=New-Label $window 'كارت الشبكة والعنوان الحالي' 256 138 422 23 10 $true
    $nicBox=New-Object Windows.Forms.ComboBox;$nicBox.SetBounds(22,165,656,34);$nicBox.DropDownStyle='DropDownList';$nicBox.FlatStyle='Flat';$nicBox.BackColor=$surface;$nicBox.ForeColor=$ink;$window.Controls.Add($nicBox)
    $null=New-Label $window 'رمز الربط المؤقت' 360 197 318 23 10 $true
    $codeBox=New-LinkField 164 223 514;$codeBox.ReadOnly=$mode -eq 'Main'
    $clipButton=New-Button $window $(if($mode -eq 'Main'){'نسخ الرمز'}else{'لصق الرمز'}) 22 219 130 34 $secondary
    $clipButton.Add_Click({
        try{
            if($mode -eq 'Main'){
                if($codeBox.Text){[Windows.Forms.Clipboard]::SetText($codeBox.Text);$clipButton.Text='تم النسخ ✓';$copyTimer.Stop();$copyTimer.Start()}
            }else{$codeBox.Text=[Windows.Forms.Clipboard]::GetText().Trim()}
        }catch{Write-LinkLog $_.Exception.Message}
    })
    $copyTimer=New-Object Windows.Forms.Timer;$copyTimer.Interval=2000
    $copyTimer.Add_Tick({$copyTimer.Stop();$clipButton.Text='نسخ الرمز';$fullCopy.Text='نسخ الرمز الكامل'})
    $fullCopy=New-Button $window 'نسخ الرمز الكامل' 410 219 268 34 $secondary
    $fullCopy.Visible=$mode -eq 'Main';$fullCopy.Enabled=$false
    if($mode -eq 'Main'){
        $codeBox.Width=232;$codeBox.TextAlign='Center';$clipButton.Enabled=$false
        $fullCopy.Add_Click({try{$currentHost=Read-LinkHost;if(!$currentHost){return};Show-ActiveLink $currentHost;if($stateL.Full){[Windows.Forms.Clipboard]::SetText($stateL.Full);$fullCopy.Text='تم النسخ ✓';$copyTimer.Stop();$copyTimer.Start()}}catch{Write-LinkLog $_.Exception.Message}})
    }
    $fireCheck=New-LinkCheck 'إطفاء جدار حماية Windows بالكامل على الرئيسية بعد التأكيد' 22 656 $false
    $fireCheck.Visible=$mode -eq 'Main'
    $runCheck=New-LinkCheck 'تشغيل البرنامج بعد الربط' 22 300 $true
    $shortcutCheck=New-LinkCheck 'إنشاء اختصار سطح المكتب' 335 343 $true
    $runCheck.Visible=$shortcutCheck.Visible=$mode -eq 'Branch'
    $ipBox=New-LinkField 22 263 165
    $ipButton=New-Button $window 'تثبيت IP للكيبل' 196 258 165 34 $secondary
    $ipLabel=New-Label $window 'عنوان مقترح، راجع حجز DHCP' 367 260 311 28 9
    $ipBox.Visible=$ipButton.Visible=$ipLabel.Visible=$mode -ne 'Check'
    $track=New-Object MorabaaUiDarkV3.ProgressTrack;$track.SetBounds(22,337,656,10);$track.Maximum=100;$window.Controls.Add($track)
    $statusL=New-Label $window 'جاهز' 22 352 656 27 10 $true
    $report=New-Object Windows.Forms.RichTextBox;$report.SetBounds(22,386,656,122);$report.BackColor=$blue;$report.ForeColor=$white;$report.ReadOnly=$true;$report.BorderStyle='None';$report.DetectUrls=$false;$window.Controls.Add($report)
    $stopButton=New-Button $window 'إغلاق' 22 525 140 43 $secondary
    $startLink=New-Button $window $caption 176 525 502 43
    $poll=New-Object Windows.Forms.Timer;$poll.Interval=250
    $nics=@()
    if(!$Preview){try{$nics=@(Get-LinkNics)}catch{Write-LinkLog $_.Exception.Message}}
    foreach($nic in $nics){[void]$nicBox.Items.Add($nic.Label)}
    function Update-LinkSuggestion {
        if($mode -eq 'Check' -or $stateL.Running){return}
        $ipBox.Clear();$ipButton.Enabled=$false
        if($nicBox.SelectedIndex -lt 0){return}
        $n=$nics[$nicBox.SelectedIndex]
        if(!$n.Wired){$ipLabel.Text='سيبقى عنوان الشبكة بدون تغيير';return}
        if($mode -eq 'Main'){
            if($n.IP -notlike '169.254.*'){$ipLabel.Text='عنوان الكيبل مضبوط. لن يتم تغييره';return}
            foreach($sub in 10,20,30,40,50,60,70,80,90){
                $candidate="192.168.$sub.1"
                if(@($nics|Where-Object {$_.Index -ne $n.Index -and [MorabaaLinkV3.Session]::SameNet($_.IP,$candidate,[Math]::Min(24,[int]$_.Prefix))}).Count -eq 0){
                    $ipBox.Text=$candidate;$ipButton.Enabled=$true;break
                }
            }
            $ipLabel.Text='للربط المباشر فقط، بدون بوابة'
            return
        }
        try{$p=Get-LinkPair $codeBox.Text;$ipBox.Text=Get-LinkSuggestion $n $p;$ipButton.Enabled=$true;$ipLabel.Text='تأكد من حجز العنوان قبل التثبيت'}catch{$ipLabel.Text='لتثبيت العنوان الصق الرمز الكامل'}
    }
    $nicBox.Add_SelectedIndexChanged({Update-LinkSuggestion})
    $codeBox.Add_TextChanged({Update-LinkSuggestion})
    if($nics.Count){
        $nicBox.SelectedIndex=0
        for($idx=0;$idx -lt $nics.Count;$idx++){if([MorabaaLinkV3.Session]::Private($nics[$idx].IP)){$nicBox.SelectedIndex=$idx;break}}
    }elseif(!$Preview){Write-LinkLog 'تأكد من اتصال كارت الشبكة.'}
    $ipButton.Add_Click({
        $ipButton.Enabled=$false
        try{
            $selectedNic=$nics[$nicBox.SelectedIndex]
            if($mode -eq 'Main'){$message=Set-LinkEthernet $selectedNic $null $ipBox.Text.Trim() -Primary}
            else{$message=Set-LinkEthernet $selectedNic (Get-LinkPair $codeBox.Text) $ipBox.Text.Trim()}
            Write-LinkLog $message
            if($message -like 'تم تثبيت*'){
                $updated=@(Get-LinkNics | Where-Object Index -eq $selectedNic.Index)
                if($updated.Count -eq 1){
                    $nics[$nicBox.SelectedIndex]=$updated[0]
                    $nicBox.Items[$nicBox.SelectedIndex]=$updated[0].Label
                }else{Write-LinkLog 'أعد فتح نافذة الربط لتحديث العنوان.'}
            }
        }catch{Write-LinkLog $_.Exception.Message}
        finally{Update-LinkSuggestion}
    })
    function Set-LinkBusy([bool]$busy){
        foreach($control in @($directoryBox,$choose,$nicBox,$startLink,$fireCheck,$runCheck,$shortcutCheck,$ipBox)){$control.Enabled=!$busy}
        $ipButton.Enabled=$false
        if(!$busy){Update-LinkSuggestion}
        $codeBox.ReadOnly=($mode -eq 'Main' -or $busy)
        $clipButton.Enabled=if($mode -eq 'Main'){[bool]$codeBox.Text}else{!$busy}
        $stopButton.Text=if($busy){'إيقاف'}else{'إغلاق'}
    }
    $startLink.Add_Click({
        if($stateL.Running){return}
        $report.Clear();$track.Value=0;$stateL.Stopping=$false
        try{
            if($nicBox.SelectedIndex -lt 0){throw 'اختر كارت الشبكة'}
            Set-LinkBusy $true
            Write-LinkLog $nics[$nicBox.SelectedIndex].Label
            switch($mode){
                'Main' {Start-LinkServe}
                'Check' {Invoke-LinkDiagnosis}
                'Branch' {Start-LinkReceive $false}
            }
            if($stateL.Running){$poll.Start()}else{Set-LinkBusy $false}
        }catch{$statusL.Text='راجع السجل وحاول مجدداً';Write-LinkLog $_.Exception.Message;Clear-LinkSession;Set-LinkBusy $false}
    })
    $poll.Add_Tick({
        if($mode -eq 'Main'){
            try{
                $live=Read-LinkHost
                if($live){
                    if($stateL.Stopping){Stop-LinkHost;return}
                    Show-ActiveLink $live
                    return
                }
                $stateL.Misses++
                if($stateL.Misses -lt 4 -or (!$stateL.Full -and $stateL.Misses -lt 60 -and (Get-Process -Id $stateL.Worker -ErrorAction SilentlyContinue))){return}
                $statusL.Text=if($stateL.Stopping){'تم إيقاف المشاركة'}elseif($stateL.Full){'انتهت جلسة المشاركة'}else{'تعذر تشغيل المشاركة بالخلفية'}
            }catch{Write-LinkLog $_.Exception.Message;$statusL.Text='تعذر تجهيز الرئيسية'}
            $poll.Stop();$stateL.HasCode=$false;$stateL.Full='';$fullCopy.Enabled=$false
            Clear-LinkSession;Set-LinkBusy $false
            return
        }
        $job=$stateL.Job
        if(!$job){return}
        $statusL.Text=$job.Status;$track.Value=$job.Percent

        if(!$job.Finished){return}
        $poll.Stop()
        try{
            if($stateL.Stopping){$statusL.Text='تم إيقاف العملية'}
            elseif($job.Error){throw $job.Error}
            elseif($mode -eq 'Main'){$statusL.Text='انتهت جلسة المشاركة'}
            elseif($job.Result -eq 'OK'){Complete-LinkReceive;$statusL.Text='اكتملت العملية — راجع السجل'}
            else{throw 'لم يكتمل النقل'}
        }catch{$statusL.Text='تعذرت العملية — راجع السجل';Write-LinkLog $_.Exception.Message}
        finally{Clear-LinkSession;Set-LinkBusy $false}
    })
    $stopButton.Add_Click({
        if(!$stateL.Running){$window.Close();return}
        if($mode -eq 'Main'){
            if(!(Confirm-LinkChange 'إيقاف المشاركة الآن؟ راح ينقطع أي نقل جارٍ. لإبقائها بالخلفية أغلق النافذة من علامة ×.')){return}
            $stateL.Stopping=$true
            try{Stop-LinkHost}catch{}
        }else{$stateL.Stopping=$true;$stateL.Job.Dispose()}
        $statusL.Text='جاري الإيقاف'
    })
    $window.Add_FormClosing({param($sender,$eventArgs) if($mode -ne 'Main' -and $stateL.Running){$eventArgs.Cancel=$true;$stateL.Stopping=$true;$stateL.Job.Dispose()}})
    if($mode -eq 'Main' -and !$Preview){
        $activeHost=Read-LinkHost
        if($activeHost){try{Show-ActiveLink $activeHost;$poll.Start()}catch{Write-LinkLog $_.Exception.Message}}
    }
    Apply-DpiLayout $window
    try{if($Preview){$window.CreateControl();if($window.Controls.Count -lt 15){throw 'Link form construction failed'}}else{[void]$window.ShowDialog($form)}}
    finally{$copyTimer.Dispose();$poll.Dispose();$window.Dispose()}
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
$h.Width=308;$sub.Width=310
$setupMain=New-Button $header 'تجهيز الرئيسية' 397 10 144 30 $secondary
$setupBranch=New-Button $header 'ربط فرعية' 550 10 146 30 $green
$diagnoseLink=New-Button $header 'تشخيص وإصلاح الربط' 397 45 299 30 $secondary
function Open-LinkMode([string]$kind){
    if($state.Running){return}
    try{Initialize-LinkType;Show-LinkWindow $kind}catch{[void][Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'الربط','OK','Error')}
}
$setupMain.Add_Click({Open-LinkMode 'Main'})
if(!$SmokeTest){
    $hostTimer=New-Object Windows.Forms.Timer
    $hostTimer.Interval=3000
    function Refresh-LinkBadge {
        $live=Read-LinkHost
        $setupMain.Text=if($live -and $live.Number){"رمز   $($live.Number)"}elseif($live -and !$live.Error){'عرض المشاركة'}else{'تجهيز الرئيسية'}
    }
    $hostTimer.Add_Tick({Refresh-LinkBadge})
    $form.Add_Shown({Refresh-LinkBadge;$hostTimer.Start()})
    $form.Add_FormClosed({$hostTimer.Dispose()})
}
$setupBranch.Add_Click({Open-LinkMode 'Branch'})
$diagnoseLink.Add_Click({Open-LinkMode 'Check'})
$modeLabel=New-Label $form 'نوع الحاسبة' 446 91 250 24 11 $true
$mainRadio=New-Object MorabaaUiDarkV3.ModeCard;$mainRadio.SetBounds(24,119,328,100);$mainRadio.Title='رئيسية';$mainRadio.Subtitle='بكب وتحديث';$mainRadio.Server=$true;$mainRadio.AccessibleName='رئيسية';$form.Controls.Add($mainRadio);$mainRadio.Checked=$true
$branchRadio=New-Object MorabaaUiDarkV3.ModeCard;$branchRadio.SetBounds(368,119,328,100);$branchRadio.Title='فرعية';$branchRadio.Subtitle='تحديث الملفات';$branchRadio.Server=$false;$branchRadio.AccessibleName='فرعية';$form.Controls.Add($branchRadio)
$archiveOption=New-Object Windows.Forms.CheckBox
$archiveOption.SetBounds(24,89,328,28)
$archiveOption.Text='أرشفة مجلد البرنامج القديم قبل التحديث'
$archiveOption.RightToLeft='Yes'
$archiveOption.ForeColor=$ink
$archiveOption.Font=$font
$archiveOption.Checked=$false
$form.Controls.Add($archiveOption)
$mainRadio.Add_CheckedChanged({
    if(-not $mainRadio.Checked){$archiveOption.Checked=$false}
    $archiveOption.Enabled=$mainRadio.Checked
})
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
    if($text.StartsWith($latestLabel)){ $text += [char]0x200F }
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
$refreshReleases=New-Button $form 'تحديث القائمة' 24 328 324 35 $secondary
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
$stopUpdate=New-Button $form 'إيقاف العملية' 144 573 552 42 ([Drawing.Color]::FromArgb(183,43,54))
$stopUpdate.Font=$start.Font
$stopUpdate.Visible=$false
$state=@{Running=$false;PS=$null;Job=$null;Context=$null;InfoIndex=0;WarnIndex=0;ErrorIndex=0}
$releaseState=@{Running=$false;PS=$null;Job=$null}
$releaseTimer=New-Object Windows.Forms.Timer;$releaseTimer.Interval=200
function Set-ReleaseChoices([string[]]$Tags){
    $selected=[string]$tagBox.SelectedItem
    $caption=if($Tags -and $Tags[0]){"$latestLabel ($($Tags[0]))"}else{$latestLabel}
    $tagBox.Items.Clear();[void]$tagBox.Items.Add($caption)
    foreach($tag in $Tags){if(-not [string]::IsNullOrWhiteSpace($tag) -and $tag -ne $latestLabel -and $tag -ne $Tags[0] -and !$tagBox.Items.Contains($tag)){[void]$tagBox.Items.Add($tag)}}
    $index=$tagBox.Items.IndexOf($selected)
    $tagBox.SelectedIndex=if($index -ge 0){$index}else{0}
    $releaseStatus.Text="الإصدارات المتوفرة: $([int]($tagBox.Items.Count - [int]($caption -eq $latestLabel)))";$releaseStatus.ForeColor=$muted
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
        $null=$ps.AddScript($source+[Environment]::NewLine+'Get-AvailableReleaseTags -Display')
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
        if($releaseState.PS.HadErrors){throw 'Cannot read downloads.json.'}
        Set-ReleaseChoices @($result | ForEach-Object {$_ -replace ' \[Beta\]$',' (تجريبي)'})
    }catch{$releaseStatus.Text='تعذر جلب القائمة — أعد المحاولة';$releaseStatus.ForeColor=[Drawing.Color]::Gold}
    finally{
        $releaseState.PS.Dispose();$releaseState.PS=$null;$releaseState.Running=$false
        $refreshReleases.Enabled=$true;$start.Enabled=$true
    }
})
$refreshReleases.Add_Click({Start-ReleaseRefresh})
if(-not $SmokeTest){$form.Add_Shown({Start-ReleaseRefresh})}
$timer=New-Object Windows.Forms.Timer;$timer.Interval=180
$phaseNames=@{
'Find installation'=@(8,'اكتشاف مسار البرنامج')
'Verify SQL server file'=@(14,'فحص ملف السيرفر وقاعدة المربع')
'Choose PC type'=@(12,'تحديد نوع الحاسبة')
'Create temporary workspace'=@(16,'تهيئة ملفات التحديث')
'Download and verify update'=@(23,'تحميل التحديث والتحقق منه')
'Extract and validate package'=@(45,'فك الضغط والتحقق')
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
        if($line -match 'Verified (LAN update|direct download|cached download)'){$downloadBar.Value=100;$downloadLabel.Text='التحميل: 100% — تم التحقق';$etaLabel.Text='المتبقي: 0'}
        if($line -match 'Automatically detected: (.+)$'){$pathBox.Text=Split-Path -Parent $Matches[1];$pathHint.Text='تم اكتشاف المسار بنجاح';$pathHint.ForeColor=[MorabaaUiDarkV3.DrawUtil]::Green}
        if($line -match 'Falling back to direct download'){$downloadBar.Value=0;$downloadLabel.Text='التحميل المباشر';$speedLabel.Text='السرعة: —';$etaLabel.Text='المتبقي: —'}
        $c=$color
        if($line -match 'UPDATE FAILED|ROLLBACK INCOMPLETE'){$c=[Drawing.Color]::LightCoral}
        elseif($line -match 'verified|successfully|Rollback complete'){$c=[Drawing.Color]::PaleGreen}
        Add-Log $line $c
    }
}
function Show-MorabaaServerPicker([string[]]$Choices,[string]$FilePath,[switch]$Preview) {
    $dialog=New-Object Windows.Forms.Form
    $dialog.Text='المربع  |  اختيار سيرفر SQL'
    $dialog.ClientSize=[Drawing.Size]::new(560,300)
    $dialog.StartPosition='CenterParent';$dialog.FormBorderStyle='FixedDialog'
    $dialog.BackColor=$canvas;$dialog.Font=$font;$dialog.MaximizeBox=$false;$dialog.MinimizeBox=$false
    $title=New-Label $dialog 'ملف ServerName.txt فارغ' 20 10 520 35 14 $true
    $title.ForeColor=[Drawing.Color]::Gold
    $description=if($Choices.Count){'اختر السيرفر المحلي الصحيح. القائمة تعرض فقط السيرفرات التي تتوفر فيها قاعدة MorabaaDB.'}else{'لم نتمكن من تأكيد وجود قاعدة MorabaaDB متاحة على هذه الحاسبة. تأكد من تشغيل SQL وصلاحيات الدخول أو اكتب اسم السيرفر داخل الملف.'}
    $null=New-Label $dialog $description 20 47 520 58 10
    $combo=New-Object Windows.Forms.ComboBox
    $combo.SetBounds(20,114,520,32);$combo.Font=$font;$combo.DropDownStyle='DropDownList'
    $combo.BackColor=$surface;$combo.ForeColor=$ink;$combo.FlatStyle='Flat'
    $dialog.Controls.Add($combo)
    foreach($instanceName in $Choices){[void]$combo.Items.Add($instanceName)}
    $combo.SelectedIndex=-1;$combo.Enabled=($Choices.Count -gt 0)
    $null=New-Label $dialog 'مسار الملف' 20 155 520 22 9
    $location=New-Object Windows.Forms.TextBox;$location.SetBounds(20,181,520,28)
    $location.ReadOnly=$true;$location.Text=$FilePath;$location.Font=$font
    $location.BackColor=$surface;$location.ForeColor=$ink;$location.BorderStyle='FixedSingle'
    $dialog.Controls.Add($location)
    $saveChoice=New-Button $dialog 'حفظ ومتابعة' 370 239 170 41 $green
    $reloadChoice=New-Button $dialog 'إعادة الفحص' 195 239 165 41 $secondary
    $cancelChoice=New-Button $dialog 'إلغاء' 20 239 165 41 $secondary
    $saveChoice.Enabled=$false
    $combo.Add_SelectedIndexChanged({$saveChoice.Enabled=($combo.SelectedIndex -ge 0)})
    $saveChoice.DialogResult='OK';$reloadChoice.DialogResult='Retry';$cancelChoice.DialogResult='Cancel'
    $dialog.CancelButton=$cancelChoice
    Apply-DpiLayout $dialog
    try{
        if($Preview){
            if($combo.Items.Count -ne $Choices.Count -or $saveChoice.Enabled){throw 'Unexpected automatic SQL selection'}
            if($Choices.Count){$combo.SelectedIndex=$Choices.Count-1;if(!$saveChoice.Enabled){throw 'SQL selection failed'}}
            return
        }
        $result=$dialog.ShowDialog($form)
        if($result -eq 'OK' -and $combo.SelectedIndex -ge 0){return [string]($combo.SelectedIndex+1)}
        if($result -eq 'Retry'){return 'R'}
        return '0'
    }finally{$dialog.Dispose()}
}


function Handle-Request($request) {
    $msg=[string]$request.Message
    if($msg.StartsWith('Enter the CURRENT version shown inside Morabaa') -or $msg.StartsWith('Confirm current Morabaa version ')){
        $request.Value=''
        try{
            if($msg -match '^Confirm current Morabaa version ([0-9.]+) '){
                $prompt="هل هذا إصدار المربع المثبّت حالياً على هذا الجهاز؟`r`n$($Matches[1])`r`nالرقم اللي تكتبه يحدد إذا كان التحديث مسموح. اضغط لا لتصحيحه."
                if([Windows.Forms.MessageBox]::Show($form,$prompt,'تأكيد الإصدار الحالي','YesNo','Warning','Button2') -eq 'Yes'){$request.Value='YES'}
            }else{
                $hint='ويندوز يعرض 1.0.0.0. اكتب الإصدار الحالي الظاهر داخل المربع، مو رقم التحديث. إذا ما تعرفه اضغط إلغاء.'
                while($true){
                    $typed=New-InputDialog 'إصدار المربع المثبّت حالياً' $hint $false
                    if([string]::IsNullOrWhiteSpace($typed)){break}
                    if($typed.Trim() -match '^(?:7\.0\.)?[1-9][0-9]{2,4}\.[0-9]{1,5}$'){$request.Value=$typed.Trim();break}
                    $hint='اكتب رقم البناء والمراجعة مفصولين بنقطة كما يظهران داخل المربع. لا تستخدم 1.0.0.0.'
                }
            }
        }catch{Add-Log $_.Exception.Message ([Drawing.Color]::LightCoral)}
        finally{$request.Signal.Set()}
        return
    }
    if($msg -eq 'ChooseLocalMorabaa'){
        $request.Value='0'
        try{$request.Value=Show-MorabaaServerPicker $request.Choices $request.FilePath}
        catch{Add-Log $_.Exception.Message ([Drawing.Color]::LightCoral)}
        finally{$request.Signal.Set()}
        return
    }
    if($request.Secure){
        $value=New-InputDialog 'SQL' 'تعذر الحصول على كلمة مرور SQL تلقائياً. أدخلها يدوياً.' $true
        if($null -eq $value){$value=New-Object Security.SecureString}
    } elseif($msg.StartsWith('EmptyServerFile|')){
        $filePath=$msg.Substring('EmptyServerFile|'.Length)
        $notice="ملف ServerName.txt فارغ.`r`n`r`n$filePath`r`n`r`nاكتب اسم سيرفر SQL الصحيح داخل الملف واحفظه، ثم اضغط نعم لإعادة الفحص أو لا لإلغاء التحديث."
        $answer=[Windows.Forms.MessageBox]::Show($form,$notice,'ملف السيرفر فارغ','YesNo','Warning')
        $value=if($answer -eq 'Yes'){''}else{'0'}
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
function Set-MorabaaUpdateBusy([bool]$busy,[bool]$isMain,[bool]$archive){
    # Disabling the focused button transfers focus to a radio. Lock both before that happens.
    $mainRadio.AutoCheck=$false
    $branchRadio.AutoCheck=$false
    foreach($control in @($mainRadio,$branchRadio,$setupMain,$setupBranch,$diagnoseLink,$start,$close,$pathBox,$browse,$detect,$tagBox,$refreshReleases)){
        $control.Enabled=(-not $busy)
    }
    $mainRadio.Checked=$isMain
    $branchRadio.Checked=(-not $isMain)
    $archiveOption.Checked=($isMain -and $archive)
    $archiveOption.Enabled=($isMain -and !$busy)
    $start.Visible=!$busy
    $stopUpdate.Enabled=$busy
    $stopUpdate.Text='إيقاف العملية'
    $stopUpdate.Visible=$busy
    if($busy){$stopUpdate.BringToFront()}
    if(!$busy){
        $mainRadio.AutoCheck=$true
        $branchRadio.AutoCheck=$true
    }
}
function Request-UpdateStop($ctx) {
    [Threading.Monitor]::Enter($ctx.SyncRoot)
    try {
        if($ctx.Committed -or $ctx.StopRequested -or $null -ne $ctx.Result){return $false}
        $ctx.StopRequested=$true
        return $true
    } finally { [Threading.Monitor]::Exit($ctx.SyncRoot) }
}
$stopUpdate.Add_Click({
    if(!$state.Running -or $state.Job.IsCompleted){return}
    $timer.Stop()
    try {
        $answer=[Windows.Forms.MessageBox]::Show($form,'تريد توقف التحديث؟ إذا بدأ استبدال الملفات، راح ترجع الملفات السابقة. انتظر انتهاء الإيقاف قبل فتح البرنامج.','تأكيد إيقاف العملية','YesNo','Warning','Button2')
        if($answer -eq 'Yes' -and (Request-UpdateStop $state.Context)){
            $stopUpdate.Enabled=$false
            $stopUpdate.Text='جارٍ الإيقاف...'
            $phaseLabel.Text='بانتظار إيقاف العملية بأمان'
            Add-Log 'تم طلب الإيقاف. انتظر اكتمال الخطوة الجارية أو استرجاع الملفات.' ([Drawing.Color]::Gold)
        }
    } finally { if($state.Running){$timer.Start()} }
})
$timer.Add_Tick({
    $timer.Stop()
    try {
        if(-not $state.Running){return}
        Drain-Engine
        $request=$null
        while($state.Context.Requests.TryDequeue([ref]$request)){
            if($state.Context.StopRequested){$request.Value='0';$request.Signal.Set()}else{Handle-Request $request}
            $request=$null
        }
        if($state.Context.Committed){$stopUpdate.Enabled=$false;$stopUpdate.Text='جارٍ إنهاء التحديث...'}
        elseif($state.Context.StopRequested){$phaseLabel.Text='بانتظار إيقاف العملية بأمان'}
        if($state.Job.IsCompleted){
            try{$null=$state.PS.EndInvoke($state.Job)}catch{Add-Log $_.Exception.Message ([Drawing.Color]::LightCoral)}
            Drain-Engine
            $ok=($state.Context.Result -eq $true)
            if($ok){$phaseLabel.Text='اكتمل التحديث — تأكد من فتح البرنامج';$phaseBar.Value=100}
            elseif($state.Context.RecoveryError){$phaseLabel.Text='تعذّر استرجاع الملفات بالكامل. لا تفتح البرنامج'}
            elseif($state.Context.Stopped){$phaseLabel.Text='تم إيقاف التحديث';$phaseBar.Value=0}
            elseif($state.Context.VersionBlocked){$phaseLabel.Text='تم منع التحديث لحماية إصدار البرنامج'}
            else{$phaseLabel.Text='التحديث لم يكتمل — راجع سجل الأخطاء'}
            $state.PS.Dispose();$state.PS=$null;$state.Running=$false
            Set-MorabaaUpdateBusy $false $state.Context.MainSelected $state.Context.ArchiveOldFolder
            if($ok){
                $msg=if($state.Context.ArchiveWarning){'اكتمل التحديث، لكن تعذر ضغط فولدر البرنامج القديم. راجع السجل. تم تنفيذ بكب SQL ونسخة الاسترجاع الوقائية.'}else{'اكتملت عملية التحديث بنجاح. تأكد من فتح برنامج المربع بصورة صحيحة.'}
                $icon=if($state.Context.ArchiveWarning){'Warning'}else{'Information'}
                [void][Windows.Forms.MessageBox]::Show($form,$msg,'اكتمل التحديث','OK',$icon)
            }elseif($state.Context.RecoveryError){
                [void][Windows.Forms.MessageBox]::Show($form,$state.Context.RecoveryError,'لا تفتح البرنامج. الاسترجاع غير مكتمل','OK','Error')
            }elseif($state.Context.Stopped){
                [void][Windows.Forms.MessageBox]::Show($form,'تم إيقاف التحديث. إذا كان البرنامج مغلقاً، يمكنك فتحه يدوياً.','تم إيقاف العملية','OK','Information')
            }elseif($state.Context.VersionBlocked){
                $detail=[string]$state.Context.VersionBlocked
                $why=if($detail -like '*unknown:*' -or $detail -like '*Cannot determine*'){
                    'تعذّر تحديد الإصدار. تأكّد من مسار المربع وافتح خصائص Morabaa 7.exe ثم التفاصيل لمراجعة إصدار الملف وإصدار المنتج.'
                }elseif($detail -like '*Downgrade blocked*'){'الإصدار المختار أقدم من المثبّت. اختر إصداراً مساوياً أو أحدث.'}
                else{'تعذّر التحقق من الإصدار.'}
                if($detail -like '*conflicting-metadata*'){$why='أرقام الإصدار داخل الملف مختلفة. راجع خصائص الملف قبل التحديث.'}
                [void][Windows.Forms.MessageBox]::Show($form,($why+[Environment]::NewLine+$detail),'تم منع التحديث','OK','Warning')
            }
        }
    } catch {Add-Log $_.Exception.Message ([Drawing.Color]::LightCoral)}
    finally{if($state.Running){$timer.Start()}}
})
$start.Add_Click({
    if($state.Running -or $releaseState.Running){return}
    if($mainRadio.Checked -eq $branchRadio.Checked){return}
    $isMain=$mainRadio.Checked
    $archiveRequested=($isMain -and $archiveOption.Checked)
    $approvedBeta=''
    if($tagBox.SelectedIndex -gt 0 -and [string]$tagBox.SelectedItem -match '^([0-9]+\.[0-9]+) \(تجريبي\)$'){
        $approvedBeta=$Matches[1]
        if([Windows.Forms.MessageBox]::Show($form,"الإصدار $approvedBeta تجريبي وقد يحتوي على أخطاء. هل تريد تثبيته؟",'إصدار تجريبي','YesNo','Warning','Button2') -ne 'Yes'){return}
    }
    $selectedType=if($isMain){'رئيسية — بكب SQL وتحديث الملفات'}else{'فرعية — تحديث الملفات فقط'}
    $answer=[Windows.Forms.MessageBox]::Show($form,($selectedType+[Environment]::NewLine+'هل حفظت العمل على هذا الجهاز وأغلقت البرنامج بكل الفرعيات المرتبطة؟ سيُغلق البرنامج إجبارياً إذا بقي مفتوحاً بعد ٣ ثوانٍ.'),'تأكيد بدء التحديث','YesNo','Question')
    if($answer -ne 'Yes'){return}
    $log.Clear();$phaseBar.Value=0;$downloadBar.Value=0;$downloadLabel.Text='التحميل: —';$speedLabel.Text='السرعة: —';$etaLabel.Text='المتبقي: —'
    $presets=@{}
    $presets['PC Type: Press Enter for MAIN, or type 0 for BRANCH']=if($isMain){''}else{'0'}
    $presets['Release tag (e.g. 684.5; Enter for latest)']=if($tagBox.SelectedIndex -le 0){''}else{([string]$tagBox.SelectedItem -split ' ')[0]}
    $context=[hashtable]::Synchronized(@{Presets=$presets;StopRequested=$false;Stopped=$false;Committed=$false;RecoveryError=$null;WorkSaved=$true;MainSelected=$isMain;ArchiveOldFolder=$archiveRequested;ExperimentalApproved=$approvedBeta;SelectedRelease=$presets['Release tag (e.g. 684.5; Enter for latest)'];InstallPath=$pathBox.Text.Trim();ManualPath=(-not [string]::IsNullOrWhiteSpace($pathBox.Text));Requests=(New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]');Result=$null;ArchiveWarning=$false;VersionBlocked=$null})
    $ps=[PowerShell]::Create()
    try{
        $null=$ps.AddCommand($EnginePath).AddParameter('UiContext',$context)
        $state.PS=$ps;$state.Context=$context;$state.InfoIndex=0;$state.WarnIndex=0;$state.ErrorIndex=0
        Set-MorabaaUpdateBusy $true $isMain $archiveRequested
        $state.Job=$ps.BeginInvoke();$state.Running=$true

        $phaseLabel.Text='جاري بدء التحديث...';$timer.Start()
    }catch{$state.Running=$false;Set-MorabaaUpdateBusy $false $isMain $archiveRequested;$ps.Dispose();Add-Log $_.Exception.Message ([Drawing.Color]::LightCoral)}
})
$close.Add_Click({$form.Close()})
$form.Add_FormClosing({param($sender,$eventArgs)if($state.Running){$eventArgs.Cancel=$true;[void][Windows.Forms.MessageBox]::Show('استخدم زر إيقاف العملية إذا كان متاحاً، أو انتظر اكتمال التحديث.','التحديث قيد التشغيل','OK','Warning')}})
$form.Add_FormClosed({$timer.Stop();$timer.Dispose();$releaseTimer.Stop();$releaseTimer.Dispose();if($releaseState.PS){try{$releaseState.PS.Stop()}catch{};$releaseState.PS.Dispose()}})
Apply-DpiLayout $form
if($SmokeTest){Initialize-LinkType;foreach($m in @("Main","Branch","Check")){Show-LinkWindow $m -Preview};
    Show-MorabaaServerPicker @() 'C:\Test\ServerName.txt' -Preview
    Show-MorabaaServerPicker @('TEST\SQL19','TEST\SQL14') 'C:\Test\ServerName.txt' -Preview
    $form.CreateControl()
    if($form.Controls.Count -lt 10 -or -not $mainRadio.Checked){throw 'Form construction failed'}
    if($archiveOption.Checked -or !$archiveOption.Enabled){throw 'ZIP default must be off'}
    $archiveOption.Checked=$true
    $branchRadio.Checked=$true
    if($archiveOption.Checked -or $archiveOption.Enabled){throw 'Branch must never archive'}
    if($mainRadio.Checked -or -not $branchRadio.Checked){throw 'Branch selection failed'}
    $mainRadio.Checked=$true
    if($archiveOption.Checked -or !$archiveOption.Enabled){throw 'ZIP must reset when switching modes'}
    if(-not $mainRadio.Checked -or $branchRadio.Checked){throw 'Main selection failed'}
    Set-DetectedMorabaaPath @('C:\Test Morabaa\Morabaa 7.exe')
    if($pathBox.Text -ne 'C:\Test Morabaa'){throw 'Path detection display failed'}
    Set-DetectedMorabaaPath @()
    if($pathBox.Text -ne 'C:\Test Morabaa'){throw 'Empty discovery overwrote the path'}
    Set-DetectedMorabaaPath @('C:\Test Morabaa\Morabaa 7.exe','D:\Other\Morabaa 7.exe')
    if($pathBox.Text -ne 'C:\Test Morabaa'){throw 'Multiple discovery overwrote the path'}
    $pathBox.Clear();$pathHint.Text='شغّل برنامج المربع ثم اضغط اكتشاف المسار';$pathHint.ForeColor=$muted
    $form.ShowInTaskbar=$false;$form.Opacity=0;$form.Show()
    [Windows.Forms.Application]::DoEvents()
    foreach($choice in @('MAIN-ZIP','BRANCH','MAIN')){
        $primary=$choice -ne 'BRANCH'
        $zipRequested=$choice -eq 'MAIN-ZIP'
        if($primary){$mainRadio.Checked=$true}else{$branchRadio.Checked=$true}
        $archiveOption.Checked=$zipRequested
        $form.ActiveControl=$start
        foreach($busy in @($true,$false)){
            Set-MorabaaUpdateBusy $busy $primary $zipRequested
            [Windows.Forms.Application]::DoEvents()
            if($stopUpdate.Enabled -ne $busy){throw 'Stop control state failed'}
            if(!$header.Enabled -or !$h.Enabled -or !$sub.Enabled -or $setupMain.Enabled -eq $busy -or $setupBranch.Enabled -eq $busy -or $diagnoseLink.Enabled -eq $busy){throw "Header state failed"}
            if($mainRadio.Checked -ne $primary -or $branchRadio.Checked -eq $primary -or $archiveOption.Checked -ne $zipRequested -or $mainRadio.Enabled -eq $busy -or $branchRadio.Enabled -eq $busy -or $archiveOption.Enabled -ne ($primary -and !$busy)){throw "Selection changed: $choice, busy=$busy"}
        }
        Write-Output "Selection stable: $choice"
    }
    $probe=[hashtable]::Synchronized(@{StopRequested=$false;Committed=$false;Result=$null})
    if(!(Request-UpdateStop $probe) -or !$probe.StopRequested -or (Request-UpdateStop $probe)){throw 'Stop request failed'}
    $probe.StopRequested=$false;$probe.Committed=$true
    if(Request-UpdateStop $probe){throw 'Late stop accepted'}
    Set-ReleaseChoices @('684.5','685.1 (تجريبي)','683.5','677.5')
    if($tagBox.Items.Count -ne 4 -or $tagBox.Items.Contains('684.5') -or $tagBox.Items[1] -ne '685.1 (تجريبي)' -or $releaseStatus.Text -notmatch '4$'){throw 'Duplicate latest or missing beta'}
    Set-ReleaseChoices @('685.1')
    if($tagBox.Items.Count -ne 1 -or $tagBox.SelectedIndex -ne 0){throw 'Single release failed'}
    Set-ReleaseChoices @('685.1','684.5')
    if($tagBox.SelectedItem -ne 'أحدث إصدار (685.1)'){throw 'Latest caption failed'}
    Set-ReleaseChoices @('684.5','684.4')
    if($tagBox.SelectedItem -ne 'أحدث إصدار (684.5)'){throw 'Latest refresh failed'}
    if($tagBox.Items.Count -ne 2 -or $tagBox.SelectedIndex -ne 0){throw 'Release dropdown failed'}
    $tagBox.SelectedIndex=1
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
