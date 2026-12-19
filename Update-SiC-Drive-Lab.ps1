# Manual signed offline-update installer. Compatible with Windows PowerShell 5.1.
[CmdletBinding()]
param([switch]$CheckOnly,[string]$Destination,[ValidateSet('auto','gitee','github')][string]$Source='auto')
$ErrorActionPreference='Stop'
$installed=[version]'3.1.1'
$root='https://gitee.com/solitudetree/sic-drive-lab-updates'
$mirror='https://github.com/bbbbenny13-cyber/sic-drive-lab-updates'
$feeds=@{gitee="$root/raw/main/latest.json";github="$mirror/releases/latest/download/latest.json"}
$order=if($Source -eq 'auto'){@('gitee','github')}else{@($Source)}
Add-Type -AssemblyName System.Net.Http
Add-Type -AssemblyName System.IO.Compression
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
function Get-VerifiedBytes([string]$Url,[long]$Limit){
 $handler=[Net.Http.HttpClientHandler]::new()
 $handler.AllowAutoRedirect=$false
 $client=[Net.Http.HttpClient]::new($handler)
 $client.DefaultRequestHeaders.UserAgent.ParseAdd('SiC-Drive-Lab/3.1')
 $cancel=[Threading.CancellationTokenSource]::new(65000)
 try{
  $uri=[uri]$Url
  for($i=0;$i -lt 8;$i++){
   if($uri.Scheme -ne 'https' -or $uri.UserInfo -or !$uri.IsDefaultPort -or $uri.DnsSafeHost -notmatch '^(?:gitee\.com|raw\.gitee\.com|raw\.giteeusercontent\.com|foruda\.gitee\.com|gitee\.com\.cn|github\.com|objects\.githubusercontent\.com|release-assets\.githubusercontent\.com)$'){throw 'Untrusted download host'}
   $response=$client.GetAsync($uri,[Net.Http.HttpCompletionOption]::ResponseHeadersRead,$cancel.Token).GetAwaiter().GetResult()
   try{
    if([int]$response.StatusCode -in 301,302,303,307,308){
      $uri=[uri]::new($uri,$response.Headers.Location);continue
    }
    if([int]$response.StatusCode -ne 200){throw "HTTP $([int]$response.StatusCode)"}
    if($response.Content.Headers.ContentLength -gt $Limit){throw 'Invalid length'}
    $stream=$response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
    $buf=[byte[]]::new(65536);$out=[IO.MemoryStream]::new()
    try{
      while(($n=$stream.ReadAsync($buf,0,$buf.Length,$cancel.Token).GetAwaiter().GetResult()) -gt 0){
        if($n+$out.Length -gt $Limit){throw 'Size exceeds limit'}
        $out.Write($buf,0,$n)
      }
      return ,$out.ToArray()
    }finally{$stream.Dispose();$out.Dispose()}
   }finally{$response.Dispose()}
  }
  throw 'Too many redirects'
 }finally{$client.Dispose();$cancel.Dispose()}
}
function Read-SignedIndex([byte[]]$Bytes){
 $doc=[Text.Encoding]::UTF8.GetString($Bytes)|ConvertFrom-Json
 $data=[Convert]::FromBase64String($doc.payload)
 $sig=[Convert]::FromBase64String($doc.signature)
 $rsa=[Security.Cryptography.RSA]::Create()
 $par=[Security.Cryptography.RSAParameters]::new()
 $par.Modulus=[Convert]::FromBase64String('sOY9H7ZIdVfpUl4DWeax5ien1iG6H2NJGr/7Pf3bDelRnUQI6A25OMz9gig9GpMLHpIUE6vlHZ6oheAnERGv1hIrJrXLOJhzyPy3IM5SpYRomNsQVQBmqYiMdS7+LHvqmrfoW3JRouPJGElALXZhrxrx9b5Q6q+zvlgk1rARt4Ac3FOtm96NHTkPykmERmRnd4rH9l2AMokQEKMg22YoczzK0wjj3Ge3bWj5W55uWLiZbEl1znm5vEI1MStz9PCAF8oZ8sFpBOe1sCpeL22DLT+W9uZpElPIcQdBKDg+bCDY8Iw1CaKDl3RfnP+xIhj23SXoOYkVOV0vfHmjL+4rD6GC6Zqtgr6ChU/Yz91B8nerrSWVgU0oK/QbvrMUSau0Uy3h12FbEvRzOhqumbL5f9vRGOm4cd2KKO3lEFlOrIHa/HmzzMgBghiWfRetQIOppQLzHFrtHTP0ZSQC3Tvp+EV/hJDxwFx5iYvzbJU8xCsucsNpLJgScjDLtdbkeze9')
 $par.Exponent=[Convert]::FromBase64String('AQAB')
 try{
   $rsa.ImportParameters($par)
   if(!$rsa.VerifyData($data,$sig,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)){throw 'Invalid signature'}
 }finally{$rsa.Dispose()}
 $m=[Text.Encoding]::UTF8.GetString($data)|ConvertFrom-Json
 if($m.product -cne 'SiC-Drive-Lab' -or $m.platform -cne 'offline-html' -or $m.version -notmatch '^\d+\.\d+\.\d+$' -or $m.tag -cne ('v'+$m.version) -or $m.asset -cne 'SiC-Drive-Lab.zip' -or $m.size -le 0 -or $m.size -gt 100MB -or $m.sha256 -notmatch '^[0-9a-f]{64}$'){throw 'Unexpected release'}
 return $m
}
function Get-HashHex([byte[]]$Data){
 $sha=[Security.Cryptography.SHA256]::Create()
 try{return [BitConverter]::ToString($sha.ComputeHash($Data)).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
}
$best=$null
foreach($site in $order){
 try{
  $offer=Read-SignedIndex (Get-VerifiedBytes $feeds[$site] 1MB)
  if(!$best -or [version]$offer.version -gt [version]$best.version){$best=$offer}
  Write-Output "$site signed version $($offer.version)"
 }catch{Write-Warning "$site unavailable or verification failed ($($_.Exception.Message))"}
}
if(!$best){throw 'No verified release source'}
if($CheckOnly){return}
if([version]$best.version -le $installed){Write-Output "Already current ($installed)";return}
if(!$Destination){$Destination=Join-Path (Split-Path $PSScriptRoot -Parent) ('SiC-Drive-Lab-'+$best.version)}
$target=[IO.Path]::GetFullPath($Destination)
if(Test-Path -LiteralPath $target){throw 'Choose a new installation directory'}
$archive=$null
foreach($site in $order){
 $href=if($site -eq 'gitee'){"$root/releases/download/$($best.tag)/$($best.asset)"}else{"$mirror/releases/download/$($best.tag)/$($best.asset)"}
 try{
  $candidate=Get-VerifiedBytes $href $best.size
  if($candidate.Length -ne $best.size -or (Get-HashHex $candidate) -ne $best.sha256){throw 'Size or SHA256 mismatch'}
  $archive=$candidate;break
 }catch{Write-Warning "$site package unavailable or invalid ($($_.Exception.Message))"}
}
if(!$archive){throw 'No verified package'}
$files=@{};$seen=@{};$total=0
foreach($item in $best.files){$files[$item.path]=$item}
if(!$files.ContainsKey('index.html') -or $files.Count -ne $best.files.Count){throw 'Invalid manifest'}
$zip=[IO.Compression.ZipArchive]::new([IO.MemoryStream]::new($archive),[IO.Compression.ZipArchiveMode]::Read)
try{
 foreach($entry in $zip.Entries){
   $name=$entry.FullName
   if(!$files.ContainsKey($name) -or $seen.ContainsKey($name) -or $name -notmatch '^(PowerLab/)?[^\\/:*?"<>|]+\.(html|json|txt|ps1|pem)$' -or $name -match '(^|/)(CON|PRN|AUX|NUL|COM\d|LPT\d)\.' -or (($entry.ExternalAttributes -shr 16) -band 61440) -eq 40960){throw 'Invalid entry name or type'}
   $total+=$entry.Length
   if($total -gt 150MB -or $entry.Length -ne $files[$name].size){throw 'Invalid unpacked size'}
   $buf=[IO.MemoryStream]::new();$s=$entry.Open()
   try{$s.CopyTo($buf);$seen[$name]=$buf.ToArray()}finally{$buf.Dispose();$s.Dispose()}
   if((Get-HashHex $seen[$name]) -ne $files[$name].sha256){throw 'Invalid file hash'}
 }
}finally{$zip.Dispose()}
if($seen.Count -ne $files.Count){throw 'Missing files'}
$stage=$target+'.staging-'+[guid]::NewGuid().ToString('N')
[IO.Directory]::CreateDirectory((Join-Path $stage 'PowerLab'))|Out-Null
foreach($name in $seen.Keys){[IO.File]::WriteAllBytes((Join-Path $stage $name),$seen[$name])}
[IO.Directory]::Move($stage,$target)
Write-Output "Installed $target\index.html. Existing files were left in place."
