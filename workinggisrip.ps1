[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

#intial settings. change only baseurl and layerid.
$BaseUrl  = "<feature or map server url here>"
#example: $BaseUrl = "https://services2.arcgis.com/<random-server-id-hex-string>/arcgis/rest/services/<name of the layer>/FeatureServer/"
#verify your layer id (its on the ArcGIS REST Directory Services page). Usually its 0 but sometimes can be 1, 2, etc.
$LayerId  = 0
$LayerUrl = "$BaseUrl/$LayerId"
$QueryUrl = "$LayerUrl/query"

#service limit restrictions
$MaxPerRequest = 1000
$OutWKID       = 102738

#layer output settings
$OutDir = Join-Path (Get-Location) "<export name goes here>"
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

#geo extent settings WKID 102738 (only change this if somehow the box extend doesn't cover your area)
$Extent = @{
    xmin = -6103990.150915139
    ymin =  4175257.748964981
    xmax = 10665861.80278
    ymax = 13115162.727178
}

#grid controls
$GridCols = 12
$GridRows = 8

#max depth for dense tiles
$MaxDepth = 6

function Invoke-ArcRest {
    param(
        [Parameter(Mandatory)] [string] $Url,
        [Parameter(Mandatory)] [hashtable] $Params,
        [int] $MaxRetries = 5
    )

    $pairs = foreach ($k in $Params.Keys) {
        "{0}={1}" -f
            [uri]::EscapeDataString($k),
            [uri]::EscapeDataString([string]$Params[$k])
    }
    $full = $Url + "?" + ($pairs -join "&")

    for ($i = 1; $i -le $MaxRetries; $i++) {
        try {
            $resp = Invoke-RestMethod -Method Get -Uri $full -TimeoutSec 120
            if ($resp.error) { throw ("ArcGIS error {0}: {1}" -f $resp.error.code, $resp.error.message) }
            return $resp
        } catch {
            if ($i -eq $MaxRetries) { throw }
            Start-Sleep -Seconds ([Math]::Min(30, 2 * $i))
        }
    }
}

function Get-TileGeoJson {
    param(
        [double] $xmin, [double] $ymin, [double] $xmax, [double] $ymax
    )

    $bbox = "$xmin,$ymin,$xmax,$ymax"

    return Invoke-ArcRest -Url $QueryUrl -Params @{
        where          = "1=1"
        geometry       = $bbox
        geometryType   = "esriGeometryEnvelope"
        inSR           = "$OutWKID"
        outSR          = "$OutWKID"
        outFields      = "*"
        returnGeometry = "true"
        f              = "geojson"
    }
}

function Export-Tile {
    param(
        [double] $xmin, [double] $ymin, [double] $xmax, [double] $ymax,
        [int] $Depth,
        [string] $NamePrefix
    )

    $geo = Get-TileGeoJson -xmin $xmin -ymin $ymin -xmax $xmax -ymax $ymax

    $count = 0
    if ($geo.features) { $count = $geo.features.Count }

    if ($count -eq 0) { return }

    #max record count bypass
    if ($count -ge $MaxPerRequest -and $Depth -lt $MaxDepth) {
        Write-Host ("Dense tile ({0} features). Subdividing at depth {1}..." -f $count, $Depth) -ForegroundColor Yellow

        $xmid = ($xmin + $xmax) / 2.0
        $ymid = ($ymin + $ymax) / 2.0

        Export-Tile -xmin $xmin -ymin $ymin -xmax $xmid -ymax $ymid -Depth ($Depth+1) -NamePrefix ($NamePrefix + "A")
        Export-Tile -xmin $xmid -ymin $ymin -xmax $xmax -ymax $ymid -Depth ($Depth+1) -NamePrefix ($NamePrefix + "B")
        Export-Tile -xmin $xmin -ymin $ymid -xmax $xmid -ymax $ymax -Depth ($Depth+1) -NamePrefix ($NamePrefix + "C")
        Export-Tile -xmin $xmid -ymin $ymid -xmax $xmax -ymax $ymax -Depth ($Depth+1) -NamePrefix ($NamePrefix + "D")
        return
    }

    #save tile
    $safeName = $NamePrefix.Replace(":", "_")
    $outPath = Join-Path $OutDir ("tile_{0}_d{1}_n{2}.geojson" -f $safeName, $Depth, $count)
    $geo | ConvertTo-Json -Depth 100 | Out-File -FilePath $outPath -Encoding utf8

    Write-Host ("Saved {0} features -> {1}" -f $count, (Split-Path $outPath -Leaf)) -ForegroundColor Green
}

Write-Host "Starting tiled export (WKID $OutWKID)..." -ForegroundColor Cyan

$dx = ($Extent.xmax - $Extent.xmin) / $GridCols
$dy = ($Extent.ymax - $Extent.ymin) / $GridRows

$tileNum = 0
for ($row = 0; $row -lt $GridRows; $row++) {
    for ($col = 0; $col -lt $GridCols; $col++) {
        $tileNum++
        $xmin = $Extent.xmin + ($col * $dx)
        $xmax = $xmin + $dx
        $ymin = $Extent.ymin + ($row * $dy)
        $ymax = $ymin + $dy

        Write-Host ("Tile {0}/{1} r{2}c{3}" -f $tileNum, ($GridRows*$GridCols), $row, $col) -ForegroundColor Cyan
        Export-Tile -xmin $xmin -ymin $ymin -xmax $xmax -ymax $ymax -Depth 0 -NamePrefix ("r{0}c{1}" -f $row, $col)
    }
}

Write-Host "Done. GeoJSON tiles saved to: $OutDir" -ForegroundColor Green
