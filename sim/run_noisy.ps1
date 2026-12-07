# Runs the noisy-codeword testbench (tb_noisy.v) for one decoder variant in xsim.
# Usage: powershell -File run_noisy.ps1 <DEFINE>   e.g. V_MASKED_V2
param([string]$Variant = "V_MASKED_V2", [string]$Suffix = "")
$ErrorActionPreference = "Stop"
# Vivado bin directory: set $env:VIVADO_BIN to override the default below.
$bin = if ($env:VIVADO_BIN) { $env:VIVADO_BIN } else { "C:\AMDDesignTools\2025.2\Vivado\bin" }
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$rtl = Join-Path $here "..\rtl"
$work = Join-Path $here ("sim_" + $Variant + $Suffix)
New-Item -ItemType Directory -Force $work | Out-Null
Copy-Item (Join-Path $here "vectors\nv_*.mem") $work -Force
Push-Location $work
$src = @("sec_and_dom","sec_add_dom","sec_mux_dom","a2b_dom","cmp_geq_dom","sec_abs_dom",
         "sec_abs_dom_v2","b2a_dom","b2a_bit_dom","masked_expand","masked_expand_v2",
         "fht_engine","fht_stream","masked_findpeaks","masked_findpeaks_v2",
         "masked_rm_decoder","masked_rm_decoder_v2","rm_decoder","rm_decoder_folded",
         "rm_decoder_bram","rm_decoder_stream") | ForEach-Object { Join-Path $rtl "$_.v" }
& "$bin\xvlog.bat" --sv -d $Variant @src (Join-Path $here "tb_noisy.v") | Out-File xvlog_out.txt
if ($LASTEXITCODE -ne 0) { Get-Content xvlog_out.txt | Select-String "ERROR"; Pop-Location; exit 1 }
& "$bin\xelab.bat" -debug off -O3 tb_noisy -s tb_noisy_snap | Out-File xelab_out.txt
if ($LASTEXITCODE -ne 0) { Get-Content xelab_out.txt | Select-String "ERROR"; Pop-Location; exit 1 }
& "$bin\xsim.bat" tb_noisy_snap -R | Tee-Object -FilePath ("noisy_" + $Variant + ".log") | Select-String "VARIANT|LATENCY|RADIUS|RESULT|MISMATCH|ERROR"
Pop-Location

