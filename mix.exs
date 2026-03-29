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
      package: package()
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
      {:rodar_release, "~> 1.0"},
      {:rodar, path: "../rodar"},
      {:ash, "~> 3.0"},
      {:ash_postgres, "~> 2.0"},
      {:phoenix_pubsub, "~> 2.0", optional: true},
      {:jason, "~> 1.4"}
    ]
  end

  defp package do
    [
      name: "rodar_ash",
      licenses: ["Apache-2.0"],
      links: %{"GitHub" => "https://github.com/rodar-project/rodar_ash"}
    ]
  end
end
