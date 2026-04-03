defmodule RodarAsh.MixProject do
  use Mix.Project

  def project do
    [
      app: :rodar_ash,
      version: "0.1.0",
      elixir: "~> 1.16",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: "Ash Framework integration for Rodar BPMN engine",
      package: package(),
      docs: docs()
    ]
  end

  def application do
    [
      extra_applications: [:logger],
      mod: {RodarAsh.Application, []}
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:rodar_release, "~> 1.0"},
      {:rodar, path: "../rodar"},
      {:ash, "~> 3.0"},
      {:ash_postgres, "~> 2.0"},
      {:phoenix_pubsub, "~> 2.0", optional: true},
      {:phoenix_live_view, "~> 1.0", optional: true},
      {:jason, "~> 1.4"},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      name: "rodar_ash",
      licenses: ["Apache-2.0"],
      links: %{"GitHub" => "https://github.com/rodar-project/rodar_ash"}
    ]
  end

  defp docs do
    [
      main: "Rodar.Ash",
      source_url: "https://github.com/rodar-project/rodar_ash",
      extras: [
        "README.md",
        "CHANGELOG.md",
        "guides/installation.md",
        "guides/liveview.md"
      ],
      groups_for_extras: [
        Guides: ~r/guides\/.*/
      ],
      groups_for_modules: [
        "Public API": [Rodar.Ash],
        Resources: [
          Rodar.Ash.ProcessDefinition,
          Rodar.Ash.ProcessInstance,
          Rodar.Ash.TaskInstance,
          Rodar.Ash.ProcessSnapshot
        ],
        Runtime: [
          Rodar.Ash.Runtime,
          Rodar.Ash.ProcessTracker,
          Rodar.Ash.DefinitionCache,
          Rodar.Ash.PubSub,
          Rodar.Ash.Rehydrator
        ],
        LiveView: [
          Rodar.Ash.Components,
          Rodar.Ash.Live
        ],
        Persistence: [
          Rodar.Ash.Persistence
        ],
        Infrastructure: [
          Rodar.Ash.Domain,
          Rodar.Ash.Repo,
          RodarAsh.Application
        ]
      ]
    ]
  end
end
