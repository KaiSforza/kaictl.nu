# Helper stuff for goose

const GOOSE_PROVIDER_CATALOG_MAPPING_PATH = ((path self | path dirname) ++ "/../data/goose-provider-catalog-mapping.json")


# Choose a session to run interactively
export def "goose session choose" [
    --name(-n): string@"nu-complete goose session names"        # Name for the chat session (e.g., 'project-x')
    --fork                    # Fork a previous session (creates new session with copied history)
    --edit                    # Edit the session conversation in $EDITOR before starting
    --history                 # Show previous messages when resuming a session
    --system: string          # Additional system prompt to customize agent behavior
    --debug                   # Enable debug output mode with full content and no truncation
    --max-tool-repetitions: int # Maximum number of consecutive identical tool calls allowed
    --max-turns: int        # Maximum number of turns allowed without user input (default: 1000)
    --container: string@"nu-complete goose containers"       # Docker container ID to run extensions inside
    --with-extension: string  # Add stdio extensions (can be specified multiple times)
    --with-streamable-http-extension: string # Add streamable HTTP extensions (can be specified multiple times)
    --with-builtin: string@"nu-complete goose builtins"    # Add builtin extensions by name (e.g., 'developer' or multiple: 'developer,github')
    --no-profile              # Don't load your default extensions, only use CLI-specified extensions
]: nothing -> any {
    let args = {
        name: $name
        fork: $fork
        edit: $edit
        history: $history
        system: $system
        debug: $debug
        max-tool-repetitions: $max_tool_repetitions
        max-turns: $max_turns
        container: $container
        with-extension: $with_extension
        with-streamable-http-extension: $with_streamable_http_extension
        with-builtin: $with_builtin
        no-profile: $no_profile
    }
    # This uses `attr structured` below, so it doesn't need to do `from json` here.
    # I then only turn the dates into datetime objects (`updated_at` can be extended to include other `*_at` fields,
    # but we only care about that one for now).
    # I then grab the model name and put it into `model_name` in the table
    let sessions = goose session list
        | update cells {|val| if ($val | is-not-empty) {$val | into datetime}} updated_at
        | upsert model_name {|row| $row.model_config?.model_name?}
        | select id name working_dir updated_at provider_name model_name

    # Offer a synthetic "new session" entry first (extra values aren't needed)
    let new_session = {id: "__new__", name: "➕ New session"}
    let choices = [
            $new_session
        ] ++ $sessions
    

    # Removed the `--display` closure, as nushell does a great job displaying the table.
    let selected = $choices
        | input list -f "Choose a goose session"
    # Error out if one is not selected, don't just return. Note the `-u` so it's a short error.
    if $selected == null { error make -u "No session chosen" }

    if ($selected == $new_session) {
        let providers = goose providers
        let provider = $providers.provider | input list -f "Choose a provider"
        # Also error out here, don't just return.
        if $provider == null { error make -u "No provider chosen" }

        let default_model = try {
            $providers | where provider == $provider | get model | first
        } catch {
            ""
        }
        let other = {id: __other__}
        let model_closure = {||
            select id cost?
            | flatten
            | sort-by --reverse {get input?}
            | prepend $other
            | input list -f
            | match $in {
                null => {error make -u "No model chosen"}
                {id: __other__} => {input "Model: "}
                $model => $model.id
            }
        }

        let provider_catalog_ids = try { open $GOOSE_PROVIDER_CATALOG_MAPPING_PATH | get $provider } catch { [] }
        let available_models = goose models $provider
        let model = match [$provider $provider_catalog_ids] {
            ["ollama", _] => { $available_models | do $model_closure }
            [_, []] => { input $"Model [($default_model)]: " --default $default_model }
            _ => { $available_models | do $model_closure }
        }

        goose session ...{
            provider: $provider
            model: $model
        } ...$args
    } else {
        goose session ...{
            resume: true
            session-id: $selected.id
        } ...$args
    }
}


# List configured providers
export def "goose providers" [--all]: nothing -> table {
    let config = open ~/.config/goose/config.yaml
    let config_rows = $config.providers
        | transpose provider settings

    let rows = if $all {
        let mapping = open $GOOSE_PROVIDER_CATALOG_MAPPING_PATH
        let mapping_rows = ($mapping | columns | each {|provider|
            {provider: $provider, settings: {model: null, configured: false, enabled: false}}
        })
        ($config_rows ++ $mapping_rows) | uniq-by provider
    } else {
        $config_rows | where {|row| ($row.settings.enabled? | default true)}
    }
    $rows
    | sort-by --natural --ignore-case provider
    | select provider settings.model settings.configured
    | rename provider model configured
}

# List available models for a provider (defaults to the active provider)
export def "goose models" [provider?: string]: nothing -> table {
    let config = open ~/.config/goose/config.yaml
    let provider = $provider | default $config.active_provider
    let models_catalog = open ~/.local/share/goose/model_catalog/models_dev_api.json
    let provider_catalog_ids = try { open $GOOSE_PROVIDER_CATALOG_MAPPING_PATH | get $provider } catch { [] }

    match [$provider $provider_catalog_ids] {
        ["ollama", _] => { ollama ls | detect columns --guess | select NAME | rename id }
        [_, []] => {
            let default_model = try { $config.providers | get $provider | get model } catch { "" }
            match ($default_model | is-not-empty) {
                true => { [{id: $default_model}] }
                false => { [] }
            }
        }
        _ => {
            let catalog_key = $provider_catalog_ids | first
            $models_catalog | get $catalog_key | get models | values
        }
    }
}


# An AI agent
export extern main [
    --help(-h)                # Print help
    --version(-V)             # Print version
]

# Configure goose settings
export extern "goose configure" [
    --help(-h)                # Print help
]

# Display goose information
export extern "goose info" [
    --verbose(-v)             # Show verbose information including config.yaml
    --check                   # Test provider connection and show status
    --help(-h)                # Print help
]

# Check that your Goose setup is working
export extern "goose doctor" [
    --help(-h)                # Print help
]

# Run one of the mcp servers bundled with goose
export extern "goose mcp" [
    --help(-h)                # Print help
    server: string
]

# Run goose as an ACP agent server on stdio
# Run goose as an ACP agent server on stdio
export extern "goose acp" [
    --with-builtin: string@"nu-complete goose builtins"    # Add builtin extensions by name (e.g., 'developer' or multiple: 'developer,github')
    --enable-scheduler                                      # Enable scheduled recipe execution
]

# Start ACP server over HTTP and WebSocket
# Start ACP server over HTTP and WebSocket
export extern "goose serve" [
    --host: string
    --port: int
    --tls                                          # Serve ACP over TLS
    --tls-cert-path: path
    --tls-key-path: path
    --platform: string@"nu-complete goose serve platform"
    --with-builtin: string@"nu-complete goose builtins"    # Add builtin extensions by name (e.g., 'developer' or multiple: 'developer,github')
    --dangerously-unauthenticated                  # Start the ACP endpoint without requiring GOOSE_SERVER__SECRET_KEY
    --allowed-origin: string                        # Allow an exact Origin value for ACP CORS; may be specified multiple times and replaces the default loopback origins
    --enable-scheduler                             # Enable scheduled recipe execution
]


# Start or resume interactive chat sessions
export extern "goose session" [
    --name(-n): string@"nu-complete goose session names"        # Name for the chat session (e.g., 'project-x')
    --session-id: string@"nu-complete goose session ids"      # Session ID (e.g., '20250921_143022')
    --resume(-r)              # Resume a previous session (last used or specified by --name/--session-id)
    --fork                    # Fork a previous session (creates new session with copied history)
    --edit                    # Edit the session conversation in $EDITOR before starting
    --history                 # Show previous messages when resuming a session
    --system: string          # Additional system prompt to customize agent behavior
    --debug                   # Enable debug output mode with full content and no truncation
    --max-tool-repetitions: int # Maximum number of consecutive identical tool calls allowed
    --max-turns: int        # Maximum number of turns allowed without user input (default: 1000)
    --container: string@"nu-complete goose containers"       # Docker container ID to run extensions inside
    --with-extension: string  # Add stdio extensions (can be specified multiple times)
    --with-streamable-http-extension: string # Add streamable HTTP extensions (can be specified multiple times)
    --with-builtin: string@"nu-complete goose builtins"    # Add builtin extensions by name (e.g., 'developer' or multiple: 'developer,github')
    --no-profile              # Don't load your default extensions, only use CLI-specified extensions
    --provider: string@"nu-complete goose providers"        # Specify the LLM provider to use (e.g., 'openai', 'anthropic')
    --model: string@"nu-complete goose models"           # Specify the model to use (e.g., 'gpt-4o', 'claude-sonnet-4-20250514')
    --help(-h)                # Print help (see more with '--help')
]

# List all available sessions
@structured [--format=json] { from json }
export extern "goose session list" [
    --ascending               # Sort by date in ascending order (oldest first)
    --working_dir(-w): path   # Filter sessions by working directory
    --limit(-l): int        # Limit the number of results
    --help(-h)                # Print help (see more with '--help')
    --format(-f): string@[text json]      # Output format (text, json)
]

# Remove sessions. Runs interactively if no ID, name, or regex is provided.
export extern "goose session remove" [
    --name(-n): string@"nu-complete goose session names"        # Name for the chat session (e.g., 'project-x')
    --session-id: string@"nu-complete goose session ids"      # Session ID (e.g., '20250921_143022')
    --regex(-r): string       # Regex for removing matched sessions (optional)
    --help(-h)                # Print help (see more with '--help')
]

# Export a session
@structured [--format=json] { from json }
export extern "goose session export" [
    --name(-n): string@"nu-complete goose session names"        # Name for the chat session (e.g., 'project-x')
    --session-id: string@"nu-complete goose session ids"      # Session ID (e.g., '20250921_143022')
    --output(-o): path        # Output file path (default: stdout)
    --format: string@[markdown json yaml html]          # Output format (markdown, json, yaml, html)
]

# Import a session from JSON or a Claude Code / Codex / Pi .jsonl
export extern "goose session import" [
    input: path             # Path to a goose session export, or a Claude Code, Codex, or Pi .jsonl transcript
]

export extern "goose session diagnostics" [
    --name(-n): string@"nu-complete goose session names"        # Name for the chat session (e.g., 'project-x')
    --session-id: string@"nu-complete goose session ids"      # Session ID (e.g., '20250921_143022')
    --output(-o): path
]

# Rename a session
export extern "goose session rename" [
    --session-id: string@"nu-complete goose session ids"      # Session ID to rename (e.g., '20250921_143022'). If omitted, prompts interactively.
    --new-name(-n): string    # New name for the session
]

# Execute commands from an instruction file or stdin
export extern "goose run" [
    --instructions(-i): path # Path to instruction file containing commands. Use - for stdin.
    --text(-t): string        # Input text to provide to goose directly
    --recipe: string          # Recipe name to get recipe file or the full path of the recipe file (use --explain to see recipe details)
    --system: string          # Additional system prompt to customize agent behavior
    --params: string          # Dynamic parameters (e.g., --params username=alice --params channel_name=goose-channel)
    --sub-recipe: string      # Sub-recipe name or file path (can be specified multiple times)
    --explain                 # Show the recipe title, description, and parameters
    --render-recipe           # Print the rendered recipe instead of running it.
    --name(-n): string@"nu-complete goose session names"        # Name for the chat session (e.g., 'project-x')
    --session-id: string@"nu-complete goose session ids"      # Session ID (e.g., '20250921_143022')
    --interactive(-s)         # Continue in interactive mode after processing initial input
    --no-session              # Run without storing a session file
    --resume(-r)              # Resume from a previous run
    --stats                   # Print generation statistics after the run completes
    --scheduled-job-id: string # ID of the scheduled job that triggered this execution (internal use)
    --debug                   # Enable debug output mode with full content and no truncation
    --max-tool-repetitions: int # Maximum number of consecutive identical tool calls allowed
    --max-turns: int        # Maximum number of turns allowed without user input (default: 1000)
    --container: string@"nu-complete goose containers"       # Docker container ID to run extensions inside
    --with-extension: string  # Add stdio extensions (can be specified multiple times)
    --with-streamable-http-extension: string # Add streamable HTTP extensions (can be specified multiple times)
    --with-builtin: string@"nu-complete goose builtins"    # Add builtin extensions by name (e.g., 'developer' or multiple: 'developer,github')
    --no-profile              # Don't load your default extensions, only use CLI-specified extensions
    --quiet(-q)               # Quiet mode. Suppress non-response output, printing only the model response to stdout
    --output-format: string@"nu-complete goose run output_format" # Output format (text, json, stream-json)
    --provider: string@"nu-complete goose providers"        # Specify the LLM provider to use (e.g., 'openai', 'anthropic')
    --model: string@"nu-complete goose models"           # Specify the model to use (e.g., 'gpt-4o', 'claude-sonnet-4-20250514')
]

# Recipe utilities for validation and deeplinking
export extern "goose recipe" [ ]

# Validate a recipe
export extern "goose recipe validate" [
recipe_name: string       # recipe name to get recipe file or full path to the recipe file to validate
]

# Generate a deeplink for a recipe
export extern "goose recipe deeplink" [
--param(-p): string       # Recipe parameter in key=value format (can be specified multiple times)
recipe_name: string       # recipe name to get recipe file or full path to the recipe file to generate deeplink
]

# Open a recipe in Goose Desktop
export extern "goose recipe open" [
--param(-p): string       # Recipe parameter in key=value format (can be specified multiple times)
recipe_name: string       # recipe name or full path to the recipe file
]

# List available recipes
@structured [--format=json] { from json }
export extern "goose recipe list" [
--format: string          # Output format (text, json)
--verbose(-v)             # Show verbose information including recipe descriptions
]

# Skill utilities
export extern "goose skills" [ ]

# List all skills available to the goose agent
export extern "goose skills list" [ ]

# Manage plugins
export extern "goose plugin" [ ]

# Install a plugin from a git repository URL
export extern "goose plugin install" [
    --auto-update             # Automatically update this plugin before plugin skills are loaded
    url: string               # URL to a git repository containing a supported plugin
]

# Update an installed git-backed plugin
export extern "goose plugin update" [
    name: string              # Name of the installed plugin to update
]

# Manage scheduled jobs
export extern "goose schedule" [ ]

# Add a new scheduled job
export extern "goose schedule add" [
    --schedule-id: string@"nu-complete goose schedule ids"     # Unique ID for the recurring scheduled job
    --cron: string            # Cron expression for the schedule
    --recipe-source: string   # Recipe source (path to file, or base64 encoded recipe string)
    --params: string          # Recipe parameter in KEY=VALUE format (can be specified multiple times)
]

# List all scheduled jobs
export extern "goose schedule list" [ ]

# Remove a scheduled job by ID
export extern "goose schedule remove" [
    --schedule-id: string@"nu-complete goose schedule ids"     # ID of the scheduled job to remove (removes the recurring schedule)
]

# List sessions created by a specific schedule
export extern "goose schedule sessions" [
    --schedule-id: string@"nu-complete goose schedule ids"     # ID of the schedule
    --limit(-l): int        # Maximum number of sessions to return
]

# Run a scheduled job immediately
export extern "goose schedule run-now" [
    --schedule-id: string@"nu-complete goose schedule ids"     # ID of the schedule to run
]

# Show cron expression examples and help
export extern "goose schedule cron-help" [ ]

# Manage gateways for external platform integrations
export extern "goose gateway" [ ]

# Show gateway status
export extern "goose gateway status" [ ]

# Start a gateway
export extern "goose gateway start" [
    --bot-token: string       # Bot token for the gateway platform
    gateway_type: string      # Gateway type (e.g., 'telegram')
]

# Stop a running gateway
export extern "goose gateway stop" [
    gateway_type: string      # Gateway type to stop (e.g., 'telegram')
]

# Generate a pairing code for a gateway
export extern "goose gateway pair" [
    gateway_type: string      # Gateway type to generate pairing code for
]

# Update the goose CLI version
export extern "goose update" [
    --canary(-c)              # Update to canary version
    --reconfigure(-r)         # Enforce to re-configure goose during update
]

# Terminal-integrated goose session
export extern "goose term" [
]

# Print shell initialization script
export extern "goose term init" [
    --name(-n): string        # Name for the terminal session
    --default                 # Make goose the default handler for unknown commands
    --dangerous-include-history # Record recent shell commands as context for @goose
    shell: string@"nu-complete goose term init shell" # Shell type (bash, zsh, fish, nu, powershell)
]

# Log a shell command to the session
export extern "goose term log" [
    command: string           # The command that was executed
]

# Run a prompt in the terminal session
export extern "goose term run" [
    ...prompt: string         # The prompt to send to goose (multiple words allowed without quotes)
]

# Print session info for prompt integration
export extern "goose term info" [ ]

# Manage local inference models
export extern "goose local-models" [ ]

# Search HuggingFace for local GGUF and MLX models
@structured [--json] { from json }
export extern "goose local-models search" [
    --limit(-l): int        # Maximum number of results
    --repo-prefix: string     # Only include repos whose id starts with this prefix
    --repo-suffix: string     # Only include repos whose id ends with this suffix
    --quant: string           # Only include variants whose quantization contains this text
    --ram-gb: int             # Override available memory used for recommendations, in GB
    --json                    # Print results as JSON
    query?: string            # Search query
]

# Download a local model from a search result
export extern "goose local-models download" [
    spec: string              # Model spec/download id, e.g. user/repo:Q4_K_M or user/repo
]

# List downloaded local models
export extern "goose local-models list" [ ]

# Delete a downloaded local model
export extern "goose local-models delete" [
    id: string                # Model ID to delete
]

# Generate the autocompletion script or Nushell module for the specified shell
export extern "goose completion" [
    --bin-name: string        # Provide a custom binary name
    shell: string@"nu-complete goose completion shell"
]

# Validate a bundled-extensions.json file
export extern "goose validate-extensions" [
    file: path                # Path to the bundled-extensions.json file
]

# Start a Goose MCP session without an LLM and inspect a stdio MCP server
export extern "goose mcp-probe" [
    --script: string          # JSON probe script; use - for stdin
    extension: string         # Stdio MCP server command to inspect
]


def "nu-complete goose serve platform" []: nothing -> list<string> {
    [ "cli" "desktop" ]
}

def "nu-complete goose run output_format" []: nothing -> list<string> {
    [ "text" "json" "stream-json" ]
}

def "nu-complete goose term init shell" []: nothing -> list<string> {
    [ "bash" "zsh" "fish" "nu" "powershell" ]
}

def "nu-complete goose completion shell" []: nothing -> list<string> {
    [ "bash" "elvish" "fish" "powershell" "nu" "zsh" ]
}

def "nu-complete goose session ids" []: nothing -> list<string> {
    goose session list | get id
}

def "nu-complete goose session names" []: nothing -> list<string> {
    goose session list | get name
}

def "nu-complete goose providers" []: nothing -> list<string> {
    goose providers | get provider
}

# Context-aware model completion: prefer an explicit `--provider` found earlier on the
# command line, otherwise fall back to the configured default provider.
def "nu-complete goose models" [place: record]: nothing -> list<string> {
    let cmd = ($place.command | default [])
    let provider = (
        try {
            let idx = ($cmd | enumerate | where item == "--provider" | get 0.index)
            let val = ($cmd | get ($idx + 1))
            if ($val | is-empty) { null } else { $val }
        } catch {
            let eq = ($cmd | where { |x| ($x | describe) == "string" and ($x | str starts-with "--provider=") } | first)
            if ($eq | is-not-empty) { $eq | str replace "--provider=" "" } else { null }
        }
    )
    let provider = ($provider | default (open ~/.config/goose/config.yaml | get active_provider))
    goose models $provider | get id
}

def "nu-complete goose schedule ids" []: nothing -> list<string> {
    []
}

def "nu-complete goose builtins" [token: record]: nothing -> list<any> {
    let items = (open ~/.config/goose/config.yaml
        | get extensions
        | transpose name settings
        | where {|row| ($row.settings.type? in ["builtin" "platform"])}
        | each {|row|
            {
                value: $row.name
                description: ($row.settings.description? | default "")
            }
        })

    let typed_text = ($token.text | str trim)
    let parts = ($typed_text | split row ",")
    let prefix_parts = if ($parts | length) > 1 { $parts | first (($parts | length) - 1) } else { [] }
    let typed = ($parts | last)
    let prefix = ($prefix_parts | str join ",")

    $items
    | where {|it| (($it.value | str starts-with $typed) and not ($it.value in $prefix_parts)) }
    | each {|it|
        let full = if ($prefix | is-empty) {
            $it.value
        } else {
            $"($prefix),($it.value)"
        }
        {
            value: $full
            description: $it.description
        }
    }
}

def "nu-complete goose containers" []: nothing -> list<string> {
    let docker = if (^which docker | is-not-empty) {
        ^docker ps -a --format '{{json .}}'
        | from json --objects
        | each { |row| $row.ID }
    } else {
        []
    }
    let podman = if (^which podman | is-not-empty) {
        let raw = (^podman ps -a --format json | from json)
        let rows = if ($raw | describe) =~ "list" { $raw } else { [$raw] }
        $rows | each { |row| ($row.ID? | default $row.Id?) }
    } else {
        []
    }
    ($docker ++ $podman)
    | where { |id| ($id | is-not-empty) }
    | str trim
    | uniq
}
