const repo = 'JacobOptimiza/rustyfiles-optimiza'

def digest [file: path] { open -r $file | hash sha256 | str uppercase }

def check-exe [file: path, version: string] {
    let b = open -r $file | into binary
    let pe = $b | bytes at 60..63 | into int --endian little
    if not ($b | bytes starts-with 0x[4d5a]) or ($b | bytes at $pe..($pe + 5)) != 0x[504500006486] {
        error make {msg: 'Se esperaba un ejecutable Windows x64.'}
    }
    # VS_FIXEDFILEINFO signature and structure version, then MS/LS file version words.
    let pos = $b | bytes index-of --end 0x[bd04effe 00000100]
    if $pos < 0 { error make {msg: 'Falta la versión del ejecutable.'} }
    let actual = [10 8 14] | each {|off|
        let start = $pos + $off
        $b | bytes at $start..($start + 1) | into int --endian little
    } | str join '.'
    if $actual != $version { error make {msg: 'Versión incompatible.'} }
}

def download [tmp: path, tag: string] {
    let name = $"rustyfiles-optimiza-($tag | str substring 4..)-x64.zip"
    let zip = $tmp | path join $name
    let result = (^gh release download $tag -R $repo -p $name -p $"($name).sha256" -D $tmp | complete)
    if $result.exit_code != 0 { error make {msg: $result.stderr} }
    if (open -r $"($zip).sha256" | str trim | str lowercase) != $"(digest $zip | str lowercase)  ($name)" {
        error make {msg: 'SHA-256 incorrecto.'}
    }
    let result = (^gh attestation verify $zip -R $repo --signer-workflow $"($repo)/.github/workflows/optimiza-release.yml" --source-ref $"refs/tags/($tag)" | complete)
    if $result.exit_code != 0 { error make {msg: $result.stderr} }
    let tar = $env.SystemRoot | path join System32 tar.exe
    let result = (^$tar -xf $zip -C $tmp rustyfiles.exe | complete)
    if $result.exit_code != 0 { error make {msg: $result.stderr} }
    $tmp | path join rustyfiles.exe
}

# Actualiza RustyFiles Optimiza sin compilar ni abrir PowerShell.
export def "rustyfiles update" [
    --test     # Verifica sin instalar
    --restore  # Recupera el ejecutable anterior sin conexión
] {
    if $test and $restore { error make {msg: 'Elige una sola operación.'} }
    if $nu.os-info.name != 'windows' or $nu.os-info.arch != 'x86_64' { error make {msg: 'Solo Windows x64.'} }
    let root = $env.LOCALAPPDATA | path join rustyfiles
    let exe = $root | path join current rustyfiles.exe
    let store = $root | path join optimiza
    let lock = $store | path join private.lock
    if not $test and ($lock | path exists) { error make {msg: 'Compilación privada protegida.'} }
    let meta = open -r ($root | path join current sq.version) | from xml | get content.0.content
    let v = $meta | where tag == version | get 0.content.0.content
    if ($meta | where tag == id | get 0.content.0.content) != 'rustyfiles' or $v !~ '^\d+\.\d+\.\d+$' {
        error make {msg: 'Comprueba la instalación oficial.'}
    }
    check-exe $exe $v
    let before = digest $exe
    let backup = $store | path join $"($v).previous.exe"
    let stamp = $store | path join $"($v).installed"
    let saved = if ($stamp | path exists) { open -r $stamp | lines } else { [] }
    let tag = if $restore {
        if ($saved | is-empty) or $saved.0 != $"($before) (digest $backup)" { error make {msg: 'Respaldo ausente o modificado.'} }
        ''
    } else {
        let prefix = $"opt-($v)-"
        let tags = (^gh api --paginate $"repos/($repo)/releases?per_page=100" --jq '.[] | select(.draft == false and .prerelease == false) | .tag_name'
            | lines | where {|t| $t | str starts-with $prefix }
            | each {|t| $t | str replace $prefix '' } | where {|n| $n =~ '^[1-9][0-9]*$' } | into int | sort)
        if ($tags | is-empty) { error make {msg: $"No hay actualización compatible con ($v)."} }
        $"($prefix)($tags | last)"
    }
    if not $test and not $restore and ($saved | length) == 2 and $saved.1 == $tag and ($saved.0 | str starts-with $"($before) ") {
        print 'Ya al día.'
        return
    }
    let tmp = mktemp -d
    try {
        let bin = if $restore { $backup } else { download $tmp $tag }
        check-exe $bin $v
        let after = digest $bin
        if $test {
            print $"Verificado ($tag) ($after)"
        } else if $before == $after {
            print 'Ya al día.'
        } else {
            mkdir $store
            let stage = $store | path join $"(random uuid).new"
            let previous = if $restore { $store | path join $"($v).replaced.exe" } else { $backup }
            try {
                cp $bin $stage
                if (digest $stage) != $after or (digest $exe) != $before or ($lock | path exists) {
                    error make {msg: 'Cambio concurrente. Reintenta.'}
                }
                cp -f $exe $previous
                if (digest $previous) != $before { error make {msg: 'Copia de respaldo incorrecta.'} }
                mv -f $stage $exe
                if (digest $exe) != $after { error make {msg: 'Revisa la instalación y el respaldo.'} }
                if not $restore { $"($after) ($before)\n($tag)\n" | save -f $stamp }
            } catch {|err|
                rm -f $stage
                error make {msg: $err.msg}
            }
            print 'Cambio verificado. Reabre RustyFiles y el dock.'
        }
    } catch {|err|
        rm -rf $tmp
        error make {msg: $err.msg}
    }
    rm -rf $tmp
}
