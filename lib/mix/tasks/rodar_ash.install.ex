if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.RodarAsh.Install do
    @moduledoc """
    Installs `rodar_ash` into a Phoenix/Ash project.

    Configures the repository, domain, formatter, test helpers, and generates
    database migrations for the Rodar Ash resources.

    ## Usage

        mix rodar_ash.install

    Or with `igniter.install`:

        mix igniter.install rodar_ash

    ## Options

    * `--repo <Module>` — Custom repo module name (default: `<App>.Repo`)
    * `--yes` / `-y` — Accept all defaults without prompting
    """

    @shortdoc "Installs rodar_ash into your project"

    use Igniter.Mix.Task

    @impl true
    def info(_argv, _source) do
      %Igniter.Mix.Task.Info{
        schema: [
          yes: :boolean,
          repo: :string
        ],
        aliases: [
          y: :yes,
          r: :repo
        ]
      }
    end

    @impl true
    def igniter(igniter) do
      opts = igniter.args.options
      otp_app = Igniter.Project.Application.app_name(igniter)

      repo =
        case opts[:repo] do
          nil -> Igniter.Project.Module.module_name(igniter, "Repo")
          repo -> Igniter.Project.Module.parse(repo)
        end

      igniter
      |> setup_formatter()
      |> configure_config(otp_app, repo)
      |> configure_dev(otp_app, repo)
      |> configure_test(otp_app, repo)
      |> setup_repo_module(otp_app, repo)
      |> setup_data_case(repo)
      |> setup_task_aliases()
      |> Igniter.Project.Application.add_new_child(repo)
      |> Ash.Igniter.codegen("install_rodar_ash")
      |> Igniter.add_notice("""
      rodar_ash has been installed!

      To enable optional PubSub broadcasting, add to your config:

          config :rodar_ash, :pubsub, name: MyApp.PubSub

      Run `mix ash.setup` to create the database and run migrations.
      """)
    end

    defp setup_formatter(igniter) do
      igniter
      |> Igniter.Project.Formatter.import_dep(:ash)
      |> Igniter.Project.Formatter.import_dep(:ash_postgres)
    end

    defp configure_config(igniter, otp_app, repo) do
      igniter
      |> Igniter.Project.Config.configure(
        "config.exs",
        otp_app,
        [:ash_domains],
        [Rodar.Ash.Domain],
        updater: fn zipper ->
          Igniter.Code.List.prepend_new_to_list(zipper, Rodar.Ash.Domain)
        end
      )
      |> Igniter.Project.Config.configure(
        "config.exs",
        otp_app,
        [:ecto_repos],
        [repo],
        updater: fn zipper ->
          Igniter.Code.List.prepend_new_to_list(zipper, repo)
        end
      )
      |> Igniter.Project.Config.configure_new(
        "config.exs",
        :rodar,
        [:persistence, :adapter],
        Rodar.Ash.Persistence
      )
      |> Igniter.Project.Config.configure_new(
        "config.exs",
        :rodar,
        [:persistence, :auto_dehydrate],
        true
      )
    end

    defp configure_dev(igniter, otp_app, repo) do
      if Igniter.Project.Config.configures_key?(igniter, "dev.exs", otp_app, [repo]) do
        igniter
      else
        igniter
        |> Igniter.Project.Config.configure_new("dev.exs", otp_app, [repo, :username], "postgres")
        |> Igniter.Project.Config.configure_new("dev.exs", otp_app, [repo, :password], "postgres")
        |> Igniter.Project.Config.configure_new(
          "dev.exs",
          otp_app,
          [repo, :hostname],
          "localhost"
        )
        |> Igniter.Project.Config.configure_new(
          "dev.exs",
          otp_app,
          [repo, :database],
          "#{otp_app}_dev"
        )
        |> Igniter.Project.Config.configure_new("dev.exs", otp_app, [repo, :pool_size], 10)
      end
    end

    defp configure_test(igniter, otp_app, repo) do
      if Igniter.Project.Config.configures_key?(igniter, "test.exs", otp_app, [repo]) do
        igniter
      else
        database =
          {:<<>>, [],
           [
             "#{otp_app}_test",
             {:"::", [],
              [
                {{:., [], [Kernel, :to_string]}, [from_interpolation: true],
                 [
                   {{:., [], [{:__aliases__, [alias: false], [:System]}, :get_env]}, [],
                    ["MIX_TEST_PARTITION"]}
                 ]},
                {:binary, [], Elixir}
              ]}
           ]}
          |> Sourceror.to_string()
          |> Sourceror.parse_string!()

        igniter
        |> Igniter.Project.Config.configure_new(
          "test.exs",
          otp_app,
          [repo, :username],
          "postgres"
        )
        |> Igniter.Project.Config.configure_new(
          "test.exs",
          otp_app,
          [repo, :password],
          "postgres"
        )
        |> Igniter.Project.Config.configure_new(
          "test.exs",
          otp_app,
          [repo, :hostname],
          "localhost"
        )
        |> Igniter.Project.Config.configure_new(
          "test.exs",
          otp_app,
          [repo, :database],
          {:code, database}
        )
        |> Igniter.Project.Config.configure_new(
          "test.exs",
          otp_app,
          [repo, :pool],
          Ecto.Adapters.SQL.Sandbox
        )
        |> Igniter.Project.Config.configure_new("test.exs", otp_app, [repo, :pool_size], 10)
      end
      |> Igniter.Project.Config.configure_new("test.exs", :ash, [:disable_async?], true)
      |> Igniter.Project.Config.configure_new(
        "test.exs",
        :rodar,
        [:persistence, :auto_dehydrate],
        false
      )
      |> Igniter.Project.Config.configure_new("test.exs", otp_app, [:skip_rehydrator], true)
    end

    defp setup_repo_module(igniter, otp_app, repo) do
      {exists?, igniter} = Igniter.Project.Module.module_exists(igniter, repo)

      if exists? do
        igniter
      else
        Igniter.Project.Module.create_module(igniter, repo, """
          use AshPostgres.Repo, otp_app: #{inspect(otp_app)}

          def installed_extensions do
            ["ash-functions", "uuid-ossp"]
          end

          def min_pg_version do
            %Version{major: 16, minor: 0, patch: 0}
          end
        """)
      end
    end

    defp setup_data_case(igniter, repo) do
      module_name = Igniter.Project.Module.module_name(igniter, "DataCase")

      contents = ~s|
        @moduledoc \"\"\"
        Test case for tests requiring database access.
        Sets up Ecto SQL Sandbox for transactional tests.
        \"\"\"

        use ExUnit.CaseTemplate

        using do
          quote do
            alias #{inspect(repo)}
          end
        end

        setup tags do
          pid = Ecto.Adapters.SQL.Sandbox.start_owner!(#{inspect(repo)}, shared: not tags[:async])
          on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
          :ok
        end
      |

      Igniter.Project.Module.find_and_update_or_create_module(
        igniter,
        module_name,
        contents,
        fn zipper -> {:ok, zipper} end,
        path: Igniter.Project.Module.proper_location(igniter, module_name, :test_support)
      )
    end

    defp setup_task_aliases(igniter) do
      igniter
      |> Igniter.Project.TaskAliases.add_alias("test", ["ash.setup --quiet", "test"],
        if_exists: {:prepend, "ash.setup --quiet"}
      )
    end
  end
else
  defmodule Mix.Tasks.RodarAsh.Install do
    @moduledoc "Installs rodar_ash. Requires the `igniter` package."
    @shortdoc @moduledoc

    use Mix.Task

    def run(_argv) do
      Mix.shell().error("""
      The task 'rodar_ash.install' requires igniter.

      Please install igniter and try again.
      For more information, see: https://hexdocs.pm/igniter
      """)

      exit({:shutdown, 1})
    end
  end
end
