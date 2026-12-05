<#
.SYNOPSIS
Installs the Foundry Hatch plugin into the repository's bootstrap environment.
.PARAMETER HawkPath
Path to Hawk, supplied by the VS Code extension or HAWK_PATH.
.PARAMETER SkipActivation
Prepare the environment without activating it, for extension subprocesses.
#>
param(
    [string] $HawkPath = $env:HAWK_PATH,
    [switch] $SkipActivation
)

function Resolve-FoundryArtifactsBase {
    $remoteUrl = git config --get remote.origin.url
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($remoteUrl)) {
        throw 'Could not read remote.origin.url. Configure the HTTPS Foundry Git remote.'
    }

    $remoteUri = $null
    if (-not [Uri]::TryCreate($remoteUrl.Trim(), [UriKind]::Absolute, [ref]$remoteUri) -or
        $remoteUri.Scheme -ne 'https') {
        throw 'Expected an HTTPS Foundry Git remote with token authentication.'
    }

    $separator = $remoteUri.UserInfo.IndexOf(':')
    if ($separator -lt 0 -or $separator -eq $remoteUri.UserInfo.Length - 1) {
        throw 'No token found in the Git remote URL. Configure a token-authenticated Foundry remote.'
    }

    $token = [Uri]::UnescapeDataString($remoteUri.UserInfo.Substring($separator + 1))
    $encodedToken = [Uri]::EscapeDataString($token)
    return "https://:${encodedToken}@$($remoteUri.Authority)/artifacts/api"
}

function Get-FoundryBootstrapPython {
    param([string] $VenvPath)

    $venvPython = Join-Path $VenvPath 'Scripts/python.exe'
    if (Test-Path -LiteralPath $venvPython -PathType Leaf) {
        return $venvPython
    }
    $condaPython = Join-Path $VenvPath 'python.exe'
    if ((Test-Path -LiteralPath $condaPython -PathType Leaf) -and
        (Test-Path -LiteralPath (Join-Path $VenvPath 'conda-meta') -PathType Container)) {
        return $condaPython
    }
    throw 'The existing .venv is not a Windows Python environment. Rename or remove it, then run this script again.'
}

function Get-FoundrySystemPython {
    $candidates = @(
        @{ Name = 'py'; Arguments = @('-3.12') },
        @{ Name = 'py'; Arguments = @('-3.11') },
        @{ Name = 'python3.12'; Arguments = @() },
        @{ Name = 'python3.11'; Arguments = @() },
        @{ Name = 'python'; Arguments = @() },
        @{ Name = 'python3'; Arguments = @() }
    )
    # Match the Python versions supported by hatch-foundry, not whichever pip.exe is on PATH.
    $probe = 'import sys; sys.exit(1) if sys.version_info[:2] not in [(3, 11), (3, 12)] else None; print(sys.executable)'
    foreach ($candidate in $candidates) {
        $command = Get-Command $candidate.Name -ErrorAction SilentlyContinue
        if (-not $command) { continue }
        $arguments = @($candidate.Arguments) + @('-c', $probe)
        try {
            $output = @(& $command @arguments 2>$null)
            if ($LASTEXITCODE -eq 0 -and $output.Count -eq 1) {
                $executable = ([string]$output[0]).Trim()
                if (-not [string]::IsNullOrWhiteSpace($executable) -and
                    (Test-Path -LiteralPath $executable -PathType Leaf)) {
                    return $executable
                }
            }
        } catch {
            # A missing launcher version or an unusable interpreter is not an install failure.
            continue
        }
    }
    throw 'Hawk and uv are unavailable. Install Python 3.11 or 3.12 with venv and pip support, or provide HAWK_PATH.'
}

function Install-FoundryHatchWithPip {
    param([string] $PythonPath, [string] $PipIndex)

    $hasPip = $false
    try {
        $null = & $PythonPath -m pip --version 2>$null
        $hasPip = $LASTEXITCODE -eq 0
    } catch {
        $hasPip = $false
    }
    if (-not $hasPip) {
        & $PythonPath -m ensurepip --upgrade
        if ($LASTEXITCODE -ne 0) {
            throw "Could not bootstrap pip in .venv (exit $LASTEXITCODE)."
        }
    }
    & $PythonPath -m pip install --disable-pip-version-check --index-url $PipIndex hatch-foundry
    if ($LASTEXITCODE -ne 0) {
        throw "pip could not install hatch-foundry (exit $LASTEXITCODE)."
    }
}

function Initialize-FoundryLocalDevelopment {
    param([string] $RepositoryPath, [string] $HawkPath, [switch] $SkipActivation)

    $ErrorActionPreference = 'Stop'
    # Trust Windows' certificate store, including corporate roots, for subsequent uv commands.
    if ([string]::IsNullOrWhiteSpace($env:UV_SYSTEM_CERTS)) {
        $env:UV_SYSTEM_CERTS = 'true'
    }
    $hawkCommand = $null
    if (-not [string]::IsNullOrWhiteSpace($HawkPath)) {
        if (-not (Test-Path -LiteralPath $HawkPath -PathType Leaf)) {
            throw 'The supplied Hawk executable was not found. Check -HawkPath or HAWK_PATH.'
        }
        $hawkCommand = (Get-Item -LiteralPath $HawkPath).FullName
    } else {
        $hawkCommand = Get-Command hawk -ErrorAction SilentlyContinue
    }
    $uvCommand = $null
    if (-not $hawkCommand) {
        $uvCommand = Get-Command uv -ErrorAction SilentlyContinue
    }

    Push-Location -LiteralPath $RepositoryPath
    try {
        Write-Host 'INFO: fetching the Foundry hatch plugin'
        $artifactsBase = Resolve-FoundryArtifactsBase
        $bundleRepository = 'ri.transforms-addons-bundle..artifacts.bundle'
        $pipIndex = "$artifactsBase/repositories/$bundleRepository/contents/release/pypi/simple/"
        $venvPath = Join-Path $RepositoryPath '.venv'
        $activatePath = Join-Path $venvPath 'Scripts/Activate.ps1'
        $hatchPath = Join-Path $venvPath 'Scripts/hatch.exe'

        if ($hawkCommand) {
            if ((Test-Path -LiteralPath $venvPath) -and
                -not (Test-Path -LiteralPath (Join-Path $venvPath 'conda-meta') -PathType Container)) {
                # Do not run a Conda install over an existing uv-created environment.
                $null = Get-FoundryBootstrapPython -VenvPath $venvPath
                if (-not (Test-Path -LiteralPath $hatchPath -PathType Leaf)) {
                    throw 'The existing uv environment has no Hatch installation. Use uv to finish setup, or rename .venv before using Hawk.'
                }
            } else {
                $condaIndex = "$artifactsBase/repositories/$bundleRepository/contents/isolated/conda/"
                # The main Transforms channel supplies Windows Python and its native dependencies.
                $pythonRepository = 'ri.transforms.python.artifacts.repository'
                $pythonIndex = "$artifactsBase/repositories/$pythonRepository/contents/isolated/conda/"
                & $hawkCommand install --quiet --prefix $venvPath --pip-environment-manager uv `
                    --conda-dependencies 'python=3.12' `
                    --conda-channels "${bundleRepository}==$condaIndex" "${pythonRepository}==$pythonIndex" `
                    --pip-dependencies hatch-foundry --pip-channels "${bundleRepository}==$pipIndex"
                if ($LASTEXITCODE -ne 0) {
                    throw "Hawk could not install the bootstrap environment (exit $LASTEXITCODE)."
                }
            }
        } elseif ($uvCommand) {
            if (-not (Test-Path -LiteralPath $venvPath)) {
                & $uvCommand venv --python 3.12 $venvPath
                if ($LASTEXITCODE -ne 0) {
                    throw "uv could not create the bootstrap environment (exit $LASTEXITCODE)."
                }
            }

            $pythonPath = Get-FoundryBootstrapPython -VenvPath $venvPath
            & $uvCommand pip install --python $pythonPath --default-index $pipIndex --index-strategy unsafe-best-match hatch-foundry
            if ($LASTEXITCODE -ne 0) {
                throw "uv could not install hatch-foundry (exit $LASTEXITCODE)."
            }
        } else {
            if (-not (Test-Path -LiteralPath $venvPath)) {
                $systemPython = Get-FoundrySystemPython
                & $systemPython -m venv $venvPath
                if ($LASTEXITCODE -ne 0) {
                    throw "Python could not create the bootstrap environment (exit $LASTEXITCODE)."
                }
            }
            $pythonPath = Get-FoundryBootstrapPython -VenvPath $venvPath
            Install-FoundryHatchWithPip -PythonPath $pythonPath -PipIndex $pipIndex
        }

        $null = Get-FoundryBootstrapPython -VenvPath $venvPath
        if (-not (Test-Path -LiteralPath $hatchPath -PathType Leaf)) {
            throw 'The bootstrap environment does not contain Scripts/hatch.exe.'
        }
        if (-not $SkipActivation) {
            if (Test-Path -LiteralPath (Join-Path $venvPath 'conda-meta') -PathType Container) {
                # Hawk emits POSIX activation commands, so activate Conda directly in PowerShell.
                $directories = @(
                    $venvPath,
                    (Join-Path $venvPath 'Library/mingw-w64/bin'),
                    (Join-Path $venvPath 'Library/usr/bin'),
                    (Join-Path $venvPath 'Library/bin'),
                    (Join-Path $venvPath 'Scripts'),
                    (Join-Path $venvPath 'bin')
                )
                $existingPath = @($env:PATH -split [IO.Path]::PathSeparator | Where-Object { $_ -notin $directories })
                $env:PATH = ($directories + $existingPath) -join [IO.Path]::PathSeparator
                $env:VIRTUAL_ENV = $venvPath
                $env:CONDA_PREFIX = $venvPath
                $env:HAWK_PREFIX = $venvPath
            } elseif (Test-Path -LiteralPath $activatePath -PathType Leaf) {
                . $activatePath
            } else {
                throw 'The bootstrap environment does not contain Scripts/Activate.ps1.'
            }
        }
    } finally {
        Pop-Location
    }
}

Initialize-FoundryLocalDevelopment -RepositoryPath $PSScriptRoot -HawkPath $HawkPath -SkipActivation:$SkipActivation
