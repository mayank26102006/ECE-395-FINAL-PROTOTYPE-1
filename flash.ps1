# flash.ps1 — build sudoku_demo and flash it into the STM32 through the ST-LINK.
#   .\flash.ps1          build + flash
# Then start the PC side:  python sudoku_gui.py
# U8 must hold the Ising bitstream (fpga_code/build/carrier25_p16_L4/carrier_top.bit).
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$gccBin = 'C:\ST\STM32CubeIDE_2.2.0\STM32CubeIDE\plugins\com.st.stm32cube.ide.mcu.externaltools.gnu-tools-for-stm32.14.3.rel1.win32_1.0.100.202602081740\tools\bin'
$cli = (Get-ChildItem C:\ST -Recurse -Filter STM32_Programmer_CLI.exe -ErrorAction SilentlyContinue | Select-Object -First 1).FullName
$elf = Join-Path $PSScriptRoot 'Debug\sudoku_demo.elf'

Write-Host '== building sudoku_demo' -ForegroundColor Cyan
$old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
& "$gccBin\arm-none-eabi-gcc.exe" -mcpu=cortex-m3 -mthumb -O2 -g3 -Wall -Wextra -ffunction-sections -fdata-sections `
    -T STM32F103C8TX_FLASH.ld --specs=nano.specs --specs=nosys.specs '-Wl,--gc-sections' '-Wl,--no-warn-rwx-segments' `
    Src\main.c Src\syscalls.c Startup\startup_stm32f103c8tx.s -o $elf 2>&1 | ForEach-Object { "$_" } |
    Where-Object { $_ -notmatch 'ld.exe|not implemented|garbage collection' }
$code = $LASTEXITCODE; $ErrorActionPreference = $old
if ($code -ne 0) { throw 'build failed' }
& "$gccBin\arm-none-eabi-size.exe" $elf

Write-Host '== flashing' -ForegroundColor Cyan
$old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
$out = & $cli -c port=SWD mode=UR freq=1000 -w $elf -v -rst 2>&1 | ForEach-Object { "$_" }
$code = $LASTEXITCODE; $ErrorActionPreference = $old
if ($code -ne 0 -or ($out -match 'Error:')) {
    $out | Select-String 'Voltage|Error' | ForEach-Object { Write-Host "   $_" -ForegroundColor DarkGray }
    throw "ST-LINK failed. 0.00 V = board unpowered; ~3.2 V = check SWDIO/SWCLK/NRST wires; retry once."
}
$out | Select-String 'verified' | ForEach-Object { "   $_" }
Write-Host 'Flashed. The FPGA boots in ~1.3 s; then run:  python sudoku_gui.py' -ForegroundColor Green
