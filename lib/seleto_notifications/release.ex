defmodule SeletoNotifications.Release do
  @moduledoc "Tasks run from a release, where Mix is not available."

  @app :seleto_notifications

  def migrate do
    Application.load(@app)

    for repo <- Application.fetch_env!(@app, :ecto_repos) do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end
  end
end
