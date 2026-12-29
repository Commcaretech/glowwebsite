param(
    [ValidateRange(1024, 65535)]
    [int]$Port = 8765
)

# Serve the complete project without requiring Python, Node, or administrator access.
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($PSScriptRoot)
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $Port)
$types = @{
    '.html' = 'text/html; charset=utf-8'
    '.css' = 'text/css; charset=utf-8'
    '.js' = 'application/javascript; charset=utf-8'
    '.json' = 'application/json; charset=utf-8'
    '.svg' = 'image/svg+xml'
    '.png' = 'image/png'
    '.jpg' = 'image/jpeg'
    '.jpeg' = 'image/jpeg'
    '.webp' = 'image/webp'
    '.ico' = 'image/x-icon'
    '.woff2' = 'font/woff2'
}

try {
    $listener.Start()
    Write-Host "GLOW is running at http://localhost:$Port/ (Ctrl+C to stop)."
    while ($true) {
        $client = $listener.AcceptTcpClient()
        try {
            $client.ReceiveTimeout = 5000
            $client.SendTimeout = 5000
            $stream = $client.GetStream()
            $reader = [IO.StreamReader]::new($stream, [Text.Encoding]::ASCII, $false, 1024, $true)
            $request = $reader.ReadLine()
            if ([string]::IsNullOrWhiteSpace($request)) { continue }
            do { $header = $reader.ReadLine() } while ($header)
            $parts = $request.Split(' ')
            $method = $parts[0]
            $relative = [Uri]::UnescapeDataString(($parts[1] -split '\?', 2)[0]).TrimStart('/')
            if (!$relative) { $relative = 'index.html' }
            $path = [IO.Path]::GetFullPath((Join-Path $root $relative))
            $status = '200 OK'
            $mime = 'text/plain; charset=utf-8'
            $body = [byte[]]@()
            if ($method -notin @('GET', 'HEAD')) {
                $status = '405 Method Not Allowed'
            } elseif (!$path.StartsWith($root + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or $relative -match '(^|[/\\])\.' -or $relative.Contains(':')) {
                $status = '403 Forbidden'
            } elseif (!(Test-Path -LiteralPath $path -PathType Leaf)) {
                $status = '404 Not Found'
            } else {
                $mime = $types[[IO.Path]::GetExtension($path).ToLowerInvariant()]
                if (!$mime) { $mime = 'application/octet-stream' }
                $body = [IO.File]::ReadAllBytes($path)
            }
            if ($status -ne '200 OK') { $body = [Text.Encoding]::UTF8.GetBytes($status) }
            $response = "HTTP/1.1 $status`r`nContent-Type: $mime`r`nContent-Length: $($body.Length)`r`nCache-Control: no-store`r`nX-Content-Type-Options: nosniff`r`nConnection: close`r`n`r`n"
            $bytes = [Text.Encoding]::ASCII.GetBytes($response)
            $stream.Write($bytes, 0, $bytes.Length)
            if ($method -ne 'HEAD') { $stream.Write($body, 0, $body.Length) }
        } catch {
            Write-Warning $_.Exception.Message
        } finally {
            if ($reader) { $reader.Dispose(); $reader = $null }
            $client.Dispose()
        }
    }
} finally {
    $listener.Stop()
}
