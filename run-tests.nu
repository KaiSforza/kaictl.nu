#!/usr/bin/env nu

# Run all exported `test ...` functions from every file under tests/.
const ROOT = (path self | path dirname)
cd $ROOT

let files = (glob "tests/*.nu"
    | where { |f| ($f | path basename) != "mod.nu" })

mut ran = 0
mut failed = 0
for file in $files {
    let defs = (^nu --no-config-file --commands $"use 'base/mod.nu' *; use '($file)' *; scope commands | where name =~ '^test ' | get name | to nuon"        | from nuon)

    for test in $defs {
        $ran += 1
        let res = (^nu --no-config-file --commands $"use 'base/mod.nu' *; use '($file)' *; ($test)" | complete)
        if $res.exit_code == 0 {
            print $"($test) ... (ansi gb)SUCCESS(ansi reset)"
        } else {
            $failed += 1
            print $"($test) ... (ansi rb)FAILURE(ansi reset)"
            print ($res.stderr | str trim)
        }
    }
}

print ""
print $"Ran ($ran) tests. ($ran - $failed) succeeded, ($failed) failed."
if $failed != 0 { exit 1 }