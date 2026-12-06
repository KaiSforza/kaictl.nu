# `goose` commands are loaded by the test runner via base/mod.nu.
use std/assert

# `goose providers` should return a table of configured providers.
export def "test goose providers" [] {
    let rows = (goose providers)
    assert (($rows | describe) =~ "table")
    assert (($rows | columns) == [provider model configured])
    assert (($rows | length) > 0)
}

export def "test goose providers all" [] {
    let rows = (goose providers --all)
    assert (($rows | describe) =~ "table")
    assert (($rows | columns) == [provider model configured])
    assert (($rows | length) > (goose providers | length))
}

# `goose models` should return models for an explicit provider.
export def "test goose models explicit provider" [] {
    let models = (goose models openai | get id)
    assert (($models | length) > 0)
    assert ("gpt-4o" in $models)
}

# `goose models` should fall back to the default provider when none is given.
export def "test goose models default provider" [] {
    let models = (goose models | get id)
    assert (($models | length) > 0)
}

# Builtins completion should support comma-separated values.
export def "test goose builtins comma completion" [] {
    let completions = ('goose run --with-builtin developer,' | commandline complete)
    assert (($completions | length) > 0)
    assert ($completions | any { |item| $item =~ "^developer," })
}

# Models completion should be context-aware of an earlier `--provider` flag.
export def "test goose models context aware provider" [] {
    let completions = ('goose run --provider openai --model ' | commandline complete)
    assert (($completions | length) > 0)
    assert ("gpt-4o" in $completions)
}

# Models completion should fall back to the default provider.
export def "test goose models context aware default" [] {
    let completions = ('goose run --model ' | commandline complete)
    assert (($completions | length) > 0)
}


# --- Extern completion coverage (commandline complete) ---

export def "test goose serve platform completion" [] {
    let c = ('goose serve --platform ' | commandline complete)
    assert ("cli" in $c)
    assert ("desktop" in $c)
}

export def "test goose run output format completion" [] {
    let c = ('goose run --output-format ' | commandline complete)
    assert ("text" in $c)
    assert ("json" in $c)
    assert ("stream-json" in $c)
}

export def "test goose term init shell completion" [] {
    let c = ('goose term init ' | commandline complete)
    assert ("bash" in $c)
    assert ("fish" in $c)
    assert ("nu" in $c)
    assert ("powershell" in $c)
    assert ("zsh" in $c)
}

export def "test goose completion shell completion" [] {
    let c = ('goose completion ' | commandline complete)
    assert ("bash" in $c)
    assert ("nu" in $c)
    assert ("zsh" in $c)
}

export def "test goose session name completion" [] {
    let c = ('goose session --name ' | commandline complete)
    assert (($c | length) > 0)
}

export def "test goose session id completion" [] {
    let c = ('goose session --session-id ' | commandline complete)
    assert (($c | length) > 0)
}

export def "test goose provider completion" [] {
    let c = ('goose run --provider ' | commandline complete)
    assert (($c | length) > 0)
}

export def "test goose model completion default provider" [] {
    let c = ('goose run --model ' | commandline complete)
    assert (($c | length) > 0)
}

export def "test goose model completion explicit provider openai" [] {
    let c = ('goose run --provider openai --model ' | commandline complete)
    assert ("gpt-4o" in $c)
}

export def "test goose model completion explicit provider anthropic equals" [] {
    let c = ('goose run --provider=anthropic --model ' | commandline complete)
    assert (($c | length) > 0)
}

export def "test goose builtins completion base" [] {
    let c = ('goose run --with-builtin ' | commandline complete)
    assert (($c | length) > 0)
    assert ("developer" in $c)
}

export def "test goose builtins comma second item" [] {
    let c = ('goose run --with-builtin developer,' | commandline complete)
    assert (($c | length) > 0)
    assert ($c | any { |x| $x =~ "^developer," })
}

export def "test goose builtins comma third item" [] {
    let c = ('goose run --with-builtin developer,analyze,' | commandline complete)
    # may be empty if no more; only assert list type
    assert (($c | describe) =~ "list")
}

export def "test goose containers completion type" [] {
    let c = ('goose session --container ' | commandline complete)
    assert (($c | describe) =~ "list")
}

export def "test goose schedule id completion empty" [] {
    let c = ('goose schedule run-now --schedule-id ' | commandline complete)
    assert (($c | length) == 0)
}

export def "test goose choose session name completion" [] {
    # session choose passes through --name
    let c = ('goose session choose --name ' | commandline complete)
    assert (($c | length) > 0)
}
