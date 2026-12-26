# Regenerates the Plumbline public API contracts in test/plumbline/api from the
# compiled modules. Run from the repository root:
#
#     mix run --no-start scripts/gen_api.exs
#
# Every file in test/plumbline/api is replaced with the surface compiled now, so
# the Git diff is the API change under review. Read it before you commit it. The
# run drops hand-written `@deny` rules; add them back if a contract gains any.

{:ok, modules} = :application.get_key(:jido_chat, :modules)
directory = "test/plumbline/api"

# One file per area keeps each contract under Plumbline's 1,500-line Credo limit.
area = fn module ->
  source = module.module_info(:compile)[:source] |> to_string() |> Path.relative_to_cwd()
  name = inspect(module)

  cond do
    String.contains?(source, "/providers/") ->
      case Regex.run(~r{/providers/([a-z]+)/}, source) do
        [_, provider] -> "provider_" <> provider
        _ -> "providers"
      end

    String.contains?(source, "/runtime") ->
      "runtime"

    String.contains?(source, "/operations/") and name =~ ~r/\.(Completed|Failed)$/ ->
      "action_results"

    String.contains?(source, "/operations/") ->
      "actions"

    String.contains?(source, "lib/jido_chat/signal/") ->
      "signals"

    String.contains?(source, "/rendering/") ->
      "rendering"

    name =~ ~r/^Jido\.Chat\.(Plugin|Sensor)(\.|$)/ ->
      "integration"

    true ->
      "core"
  end
end

File.rm_rf!(directory)
File.mkdir_p!(directory)

for {key, group} <- Enum.group_by(modules, area) do
  blocks =
    for module <- Enum.sort_by(group, &inspect/1) do
      case Plumbline.API.read(module) do
        :internal ->
          "  internal #{inspect(module)}\n"

        declarations ->
          "  public_api #{inspect(module)} do\n" <>
            Enum.map_join(declarations, "", &"    #{&1}\n") <> "  end\n"
      end
    end

  body =
    "defmodule Jido.Chat.PublicAPI.#{Macro.camelize(key)}Test do\n" <>
      "  use Plumbline.APICase, async: true\n\n" <> Enum.join(blocks, "\n") <> "end\n"

  File.write!(Path.join(directory, "#{key}_api_test.exs"), body)
  IO.puts("#{key}: #{length(group)}")
end

Mix.Task.run("format", Path.wildcard(Path.join(directory, "*.exs")))
