# Tests MilvagoOS in a virtual machine that stays up between two calls.
#   .\vm.ps1 newdisk boot:iso wait:60 shot:installer     start the install medium
#   .\vm.ps1 click:720x560 wait:2 shot:next              drive it, look at it
#   .\vm.ps1 boot:disk wait:40 shot:installed            start the installed disk
#   .\vm.ps1 -Remove                                     stop and delete the machine
# Steps are listed in vm.sh. Screenshots land in out\.
#   .\vm.ps1 -Shell 'aa-status | head' sh                 run a command in the debug shell (see vm.sh)
[CmdletBinding(PositionalBinding = $false)]
param([switch]$Remove, [string]$Shell = '', [string]$ShellFile = '', [int]$Wait = 3, [Parameter(ValueFromRemainingArguments)][string[]]$Steps)

if ($Remove) {
    docker rm -f milvagoos-vm | Out-Null
    docker volume rm milvagoos-vm | Out-Null
    return
}
if (-not (docker ps -q -f 'name=^milvagoos-vm$')) {
    docker rm -f milvagoos-vm 2>$null | Out-Null
    docker run -d --name milvagoos-vm --privileged `
        -v "${PSScriptRoot}:/src:ro" -v "${PSScriptRoot}\out:/out" -v milvagoos-vm:/vm `
        debian:trixie sleep infinity | Out-Null
    docker exec milvagoos-vm bash -c "apt-get update -qq && apt-get install -y -qq --no-install-recommends qemu-system-x86 ovmf socat fdisk grub-common openssh-client > /dev/null"
}
# -ShellFile: the command comes from a file (plain ASCII), which spares it two
# layers of quoting. The file is read through the mounted project folder.
$cmdFile = if ($ShellFile) { '/src/' + (Resolve-Path $ShellFile).Path.Substring($PSScriptRoot.Length + 1).Replace('\', '/') } else { '' }
docker exec -e "VM_CMD=$Shell" -e "VM_CMD_FILE=$cmdFile" -e "VM_WAIT=$Wait" milvagoos-vm bash -c "tr -d '\r' < /src/vm.sh > /tmp/vm.sh && bash /tmp/vm.sh $($Steps -join ' ')"
