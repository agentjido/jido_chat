defmodule Jido.Chat.MixProject do
  use Mix.Project

  @version "3.0.0-dev"
  @source_url "https://github.com/agentjido/jido_chat"
  @description "Chat SDK, Agent integration, and optional messaging Runtime for Jido"

  def project do
    [
      app: :jido_chat,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      compilers: [:boundary] ++ Mix.compilers(),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases(),
      name: "Jido Chat",
      description: @description,
      source_url: @source_url,
      homepage_url: @source_url,
      package: package(),
      docs: docs(),
      test_coverage: [
        tool: ExCoveralls,
        summary: [threshold: 90],
        export: "excoveralls"
      ],
      dialyzer: [
        plt_add_apps: [:mix, :ex_unit, :jido]
      ]
    ]
  end

  def cli do
    [
      preferred_envs: [
        quality: :test,
        q: :test,
        "test.contracts": :test,
        cover: :test,
        coveralls: :test,
        "coveralls.json": :test,
        "coveralls.github": :test,
        "coveralls.html": :test
      ]
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      # SDK: execution, Signals, Markdown, JSON, schemas, and errors.
      # MDEx 0.16 needs an explicit parser. Existing 0.15 hosts lock their own parser.
      {:mdex, "~> 0.15.0 or ~> 0.16.0"},
      {:mdex_native, "~> 0.3.7 or ~> 0.4.1 or ~> 0.5.0"},
      {:jason, "~> 1.4"},
      {:splode, "~> 0.3.0"},

      # Core execution runtime and Agent Plugin DSL. The host starts each Jido instance.
      {:jido, "~> 3.0.0-beta.3"},
      # Released jido 3.0.0-beta.3 requires zoi ~> 0.19.0. Drop the override once a
      # jido release accepts ~> 0.20.1.
      {:zoi, "~> 0.20.1", override: true},
      {:spark, "~> 2.7", runtime: false},

      # Compile-time checks for Core, Integration, and Runtime dependencies.
      {:boundary, "~> 0.11", runtime: false},

      # Provider-only SDKs. Req, Mint, and WebSockex are already in Jido's dependency graph.
      {:amarula, "~> 0.6.2", optional: true},
      {:ex_gram, "~> 0.71.0 or ~> 0.72.0", optional: true},
      {:jose, "~> 1.11.13", optional: true},
      {:mint_web_socket, "~> 1.0.6", optional: true},
      {:xdk_elixir, "~> 1.0", optional: true},

      # Tests and coverage.
      {:covenant, "~> 0.2.0", only: [:dev, :test], runtime: false},
      {:excoveralls, "~> 0.18", only: :test},

      # Formatting, static checks, and documentation.
      {:sourceror, "~> 1.7", only: [:dev, :test], runtime: false},
      {:plumbline, "1.0.0-rc.3", only: [:dev, :test], runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:doctor, "~> 0.21", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.40.4", only: :dev, runtime: false},

      # Optional local hooks and release commands.
      {:git_hooks, "~> 0.8", only: :dev, runtime: false},
      {:git_ops, "~> 2.9", only: :dev, runtime: false}
    ]
  end

  defp aliases do
    [
      setup: ["deps.get"],
      install_hooks: ["git_hooks.install"],
      q: ["quality"],
      "test.contracts": ["covenant.check"],
      cover: ["coveralls"],
      quality: [
        "format --check-formatted",
        "compile --warnings-as-errors",
        "credo --strict --all",
        "dialyzer",
        "doctor --raise"
      ]
    ]
  end

  defp package do
    [
      files: [
        "lib",
        "guides",
        "mix.exs",
        "README.md",
        "LICENSE",
        "CHANGELOG.md",
        "usage-rules.md"
      ],
      maintainers: ["Mike Hostetler"],
      licenses: ["Apache-2.0"],
      links: %{
        "Discord" => "https://jido.run/discord",
        "Documentation" => "https://hexdocs.pm/jido_chat",
        "GitHub" => @source_url,
        "Website" => "https://jido.run"
      }
    ]
  end

  defp docs do
    [
      main: "readme",
      source_ref: "v#{@version}",
      source_url: @source_url,
      extras: [
        "README.md",
        "CHANGELOG.md",
        "CONTRIBUTING.md",
        "guides/adapter_test_kit.md",
        "guides/contracts.md",
        "guides/static_sdk.md",
        "guides/agent_plugin.md",
        "guides/runtime.md",
        "guides/storage_adapters.md",
        "guides/public_api.md",
        "guides/source_layout.md",
        "guides/providers.md",
        "guides/providers/telegram.md",
        "guides/providers/telegram-contracts.md",
        "guides/providers/discord.md",
        "guides/providers/discord-operation-matrix.md",
        "guides/providers/slack.md",
        "guides/providers/signal.md",
        "guides/providers/x.md",
        "guides/providers/github.md",
        "guides/providers/teams.md",
        "guides/providers/whatsapp.md",
        "guides/architecture.md",
        "guides/public_signal_migration.md"
      ],
      groups_for_extras: [
        Guides: ~r"^guides/[^/]+\.md$",
        Providers: ~r"^guides/providers/"
      ],
      groups_for_modules: [
        "Client and SDK": [
          Jido.Chat,
          Jido.Chat.Client,
          Jido.Chat.Adapter,
          Jido.Chat.Delivery,
          Jido.Chat.AI,
          Jido.Chat.Error,
          Jido.Chat.Errors,
          Jido.Chat.Errors.Contract,
          Jido.Chat.Errors.Validation,
          Jido.Chat.Operations.Definition
        ],
        "Portable Values": [
          Jido.Chat.Actor,
          Jido.Chat.Content,
          Jido.Chat.FileSource,
          Jido.Chat.IdentitySource,
          Jido.Chat.Media,
          Jido.Chat.Message,
          Jido.Chat.Post,
          Jido.Chat.Principal,
          Jido.Chat.ResourceRef
        ],
        "Identity and Authorization": ~r/^Jido\.Chat\.(IdentityProvider|Authorizer)(\.|$)/,
        "Agent Plugin and Sensor": ~r/^Jido\.Chat\.(Plugin|Sensor)(\.|$)/,
        "Telegram Provider": ~r/^Jido\.Chat\.Telegram(\.|$)/,
        "Discord Provider": ~r/^Jido\.Chat\.Discord(\.|$)/,
        "Slack Provider": ~r/^Jido\.Chat\.Slack(\.|$)/,
        "Signal Messenger Provider": source_dir("providers/signal"),
        "X Provider": ~r/^Jido\.Chat\.X(\.|$)/,
        "GitHub Provider": ~r/^Jido\.Chat\.GitHub(\.|$)/,
        "Microsoft Teams Provider": ~r/^Jido\.Chat\.Teams(\.|$)/,
        "WhatsApp Provider": ~r/^(Jido\.Chat\.WhatsApp(\.|$)|Mix\.Tasks\.JidoChat\.Whatsapp)/,
        Actions: source_dir("operations"),
        Signals: source_dir("signal"),
        Rendering: source_dir("rendering"),
        Runtime: ~r/^Jido\.Chat\.Runtime(\.|$)/,
        "Adapter Test Kit": ~r/^Jido\.Chat\.AdapterTestKit(\.|$)/
      ]
    ]
  end

  # Groups the modules defined under lib/jido_chat/<dir>. Generated Actions have flat
  # names, and the Signal Messenger provider shares the Jido.Chat.Signal prefix with
  # core Signals, so the source file decides these groups.
  defp source_dir(dir) do
    fragment = "/lib/jido_chat/#{dir}/"
    fn metadata -> String.contains?(to_string(metadata[:source_path]), fragment) end
  end
end
