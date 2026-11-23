if (-not (Test-Path $sf)) { throw 'najpierw krok 1: Prepare' }
$t0 = New-Object DateTime ([int64](Get-Content $sf -Raw).Trim()), ([DateTimeKind]::Utc)
$new = { param($i) $i.CreationTimeUtc -ge $t0 -or $i.LastWriteTimeUtc -ge $t0 }
