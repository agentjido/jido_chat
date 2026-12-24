defmodule Jido.Chat.RuntimeCoverageStorageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Runtime.Bridge.Binding
  alias Jido.Chat.Runtime.Connection.Declaration, as: ConnectionDeclaration
  alias Jido.Chat.Runtime.Room.{Declaration, HistoryRecord, Membership, Reaction, Record}
  alias Jido.Chat.Runtime.Storage.{Dets, Engine}

  @moduletag :tmp_dir

  @snapshot_key :jido_chat_runtime_snapshot
  @history_key :jido_chat_runtime_history
  @at ~U[2026-11-16 10:00:00Z]

  setup %{tmp_dir: tmp_dir} do
    table = :"jido_chat_coverage_dets_#{System.unique_integer([:positive])}"
    %{table: table, path: Path.join(tmp_dir, "storage.dets")}
  end

  describe "Outbox and Links through Dets" do
    setup :start_storage

    test "work listing filters by account and status and rejects invalid filters", %{storage: storage} do
      first = %{id: "work-a", account_id: "support", status: :pending}
      second = %{id: "work-b", account_id: "support", status: :claimed}
      other = %{id: "work-c", account_id: "other", status: :pending}

      for work <- [second, other, first], do: assert({:ok, ^work} = Dets.put_work(storage, work))

      assert {:ok, [^first, ^second]} = Dets.list_work(storage, "support")
      assert {:ok, [^first]} = Dets.list_work(storage, "support", status: :pending)
      assert {:ok, []} = Dets.list_work(storage, "support", status: :completed)
      assert {:error, :invalid_status} = Dets.list_work(storage, "support", status: :bogus)
      assert {:error, :invalid_options} = Dets.list_work(storage, "support", %{status: :pending})
      assert {:error, :invalid_id} = Dets.list_work(storage, "")
      assert {:error, :invalid_work_id} = Dets.get_work(storage, "")
    end

    test "work updates require existing work in the expected status", %{storage: storage} do
      work = %{id: "work-1", account_id: "support", status: :pending}
      assert {:ok, ^work} = Dets.put_work(storage, work)
      assert {:ok, ^work} = Dets.put_work(storage, work)
      assert {:error, :storage_conflict} = Dets.put_work(storage, %{work | account_id: "other"})

      assert {:error, :work_not_found} =
               Dets.update_work(storage, "missing", :pending, %{status: :claimed})

      assert {:error, :work_conflict} =
               Dets.update_work(storage, "work-1", :claimed, %{status: :submitted})

      assert {:error, :invalid_id} = Dets.update_work(storage, "", :pending, %{status: :claimed})

      assert {:ok, %{status: :claimed, lease_owner: "node:1"}} =
               Dets.update_work(storage, "work-1", :pending, %{status: :claimed, lease_owner: "node:1"})

      assert {:ok, %{status: :claimed, lease_owner: "node:1"}} = Dets.get_work(storage, "work-1")

      # An update without :status keeps the current status instead of reporting missing work.
      assert {:ok, %{status: :claimed, last_error: "busy"}} =
               Dets.update_work(storage, "work-1", :claimed, %{last_error: "busy"})

      assert {:error, :invalid_work_update} =
               Dets.update_work(storage, "work-1", :claimed, %{status: :submitted, owner: "x"})

      assert {:error, :invalid_work_transition} =
               Dets.update_work(storage, "work-1", :claimed, %{status: :completed})

      assert {:ok, %{status: :claimed, last_error: "busy"}} = Dets.get_work(storage, "work-1")
    end

    test "links reject invalid identity and conflicting provider mappings", %{storage: storage} do
      link = %{
        account_id: "support",
        local_message_id: "local-1",
        external_room_id: "provider-room",
        external_message_id: "provider-1"
      }

      assert {:ok, ^link} = Dets.put_link(storage, link)
      assert {:error, :invalid_link} = Dets.put_link(storage, %{link | external_message_id: ""})

      assert {:error, :storage_conflict} =
               Dets.put_link(storage, %{link | external_message_id: "provider-2"})

      other = %{link | local_message_id: "local-2", external_message_id: "provider-3"}
      assert {:ok, ^other} = Dets.put_link(storage, other)

      assert {:ok, [^link]} = Dets.links_for_local(storage, "support", "local-1")
      assert {:ok, [^other]} = Dets.links_for_local(storage, "support", "local-2")
      assert {:ok, []} = Dets.links_for_local(storage, "other", "local-1")
      assert {:error, :invalid_id} = Dets.link_for_local(storage, "support", "")
      assert {:error, :invalid_id} = Dets.links_for_local(storage, "", "local-1")
      assert {:error, :invalid_id} = Dets.link_for_external(storage, "support", "", "provider-1")
      assert {:ok, nil} = Dets.link_for_external(storage, "support", "provider-room", "provider-2")
    end

    test "commit rejects unknown commands without changing state", %{storage: storage} do
      work = %{id: "work-commit", account_id: "support", status: :pending}

      assert {:error, :invalid_storage_command} =
               Dets.commit(storage, [{:put_work, work}, {:unknown_command, work}])

      assert {:ok, nil} = Dets.get_work(storage, "work-commit")
      assert {:error, :invalid_storage_query} = Engine.query(Engine.new(), {:unknown_query, "x"})
    end
  end

  describe "Rooms and Room declarations through Dets" do
    setup :start_storage

    test "room updates and deletes report missing, invalid, and stale records", %{storage: storage} do
      record = room("room/update")
      assert {:ok, ^record} = Dets.insert_room(storage, record)
      assert {:ok, next} = Record.update(record, %{name: "Next"})

      assert {:error, :room_not_found} = Dets.update_room(storage, "room/missing", 1, next)

      assert {:error, :invalid_room_record} =
               Dets.update_room(storage, record.id, 1, %{next | metadata: %{1 => "x"}})

      assert {:error, reason} = Dets.update_room(storage, "", 1, next)
      assert is_binary(reason)

      assert {:ok, ^next} = Dets.update_room(storage, record.id, 1, next)
      assert {:ok, ^next} = Dets.get_room(storage, record.id)

      assert {:error, :room_not_found} = Dets.delete_room(storage, "room/missing", 1)
      assert {:error, reason} = Dets.delete_room(storage, "", 1)
      assert is_binary(reason)
      assert {:ok, :ok} = Dets.delete_room(storage, record.id, 2)
      assert {:ok, nil} = Dets.get_room(storage, record.id)

      assert {:error, :invalid_room_id} = Dets.get_room(storage, "")
      assert {:error, :invalid_room_cursor} = Dets.list_rooms(storage, after: "")
      assert {:error, :invalid_options} = Dets.list_rooms(storage, %{kind: :group})
    end

    test "declaration updates and deletes enforce identity, revision, and desired state",
         %{storage: storage} do
      declaration = Declaration.new!(%{room_id: "room/declared", definition_key: "team"})
      assert {:ok, ^declaration} = Dets.insert_room_declaration(storage, declaration)
      assert {:ok, ^declaration} = Dets.get_room_declaration(storage, declaration.room_id)
      assert {:ok, nil} = Dets.get_room_declaration(storage, "room/missing")
      assert {:ok, stopped} = Declaration.set_desired(declaration, :stopped)

      assert {:error, :room_declaration_not_found} =
               Dets.update_room_declaration(storage, "room/missing", 1, stopped)

      assert {:error, :invalid_room_declaration_update} =
               Dets.update_room_declaration(storage, declaration.room_id, 1, %{
                 stopped
                 | definition_key: "other"
               })

      assert {:error, :invalid_room_declaration} =
               Dets.update_room_declaration(storage, declaration.room_id, 1, %{stopped | desired: :paused})

      assert {:error, :room_declaration_conflict} =
               Dets.delete_room_declaration(storage, declaration.room_id, 1)

      assert {:error, :room_declaration_not_found} =
               Dets.delete_room_declaration(storage, "room/missing", 1)

      assert {:ok, ^stopped} = Dets.update_room_declaration(storage, declaration.room_id, 1, stopped)
      assert {:ok, :ok} = Dets.delete_room_declaration(storage, declaration.room_id, 2)
      assert {:ok, []} = Dets.list_room_declarations(storage)
    end
  end

  describe "memberships, history, and reactions through Dets" do
    setup :start_storage

    test "membership updates keep member identity and queries validate options", %{storage: storage} do
      alice = Membership.new!(%{room_id: "room/members", member: "alice"})
      bob = Membership.new!(%{room_id: "room/members", member: "bob"})
      assert {:ok, ^alice} = Dets.insert_membership(storage, alice)
      assert {:ok, ^bob} = Dets.insert_membership(storage, bob)

      assert {:ok, ^alice} = Dets.get_membership(storage, alice.room_id, alice.member_key)
      assert {:ok, nil} = Dets.get_membership(storage, alice.room_id, "missing")

      [first, second] = Enum.sort_by([alice, bob], & &1.member_key)
      assert {:ok, [^first]} = Dets.list_memberships(storage, "room/members", limit: 1)
      assert {:ok, [^second]} = Dets.list_memberships(storage, "room/members", after: first.member_key)
      assert {:error, :invalid_options} = Dets.list_memberships(storage, "room/members", %{limit: 1})
      assert {:error, :invalid_options} = Dets.list_memberships(storage, "room/members", status: :gone)
      assert {:error, :invalid_id} = Dets.list_memberships(storage, "")

      assert {:ok, suspended} = Membership.transition(alice, :suspended, "operator")

      assert {:error, :membership_not_found} =
               Dets.update_membership(storage, alice.room_id, "missing", 1, suspended)

      assert {:error, :invalid_membership_update} =
               Dets.update_membership(storage, alice.room_id, alice.member_key, 1, %{
                 suspended
                 | inserted_at: DateTime.add(alice.inserted_at, 1)
               })

      assert {:error, :invalid_membership} =
               Dets.update_membership(storage, alice.room_id, alice.member_key, 1, %{
                 suspended
                 | status: :gone
               })

      assert {:ok, ^suspended} =
               Dets.update_membership(storage, alice.room_id, alice.member_key, 1, suspended)

      assert {:ok, [^suspended]} = Dets.list_memberships(storage, "room/members", status: :suspended)
    end

    test "history rejects reused sequences and unknown cursors", %{storage: storage} do
      first = history("room/history", "message-1", 1)
      assert {:ok, ^first} = Dets.insert_history(storage, first)
      assert {:ok, ^first} = Dets.get_history(storage, first.room_id, first.message_id)
      assert {:ok, nil} = Dets.get_history(storage, first.room_id, "missing")

      assert {:error, :history_sequence_conflict} =
               Dets.insert_history(storage, history("room/history", "message-2", 1))

      assert {:ok, 1} = Dets.last_history_sequence(storage, "room/history")
      assert {:ok, 0} = Dets.last_history_sequence(storage, "room/empty")
      assert {:error, :invalid_id} = Dets.last_history_sequence(storage, "")

      assert {:error, :invalid_history_cursor} =
               Dets.list_history(storage, "room/history", before: "missing")

      assert {:error, :invalid_history_cursor} =
               Dets.list_history(storage, "room/history", after: "missing")

      assert {:error, :invalid_options} = Dets.list_history(storage, "room/history", %{limit: 1})

      assert {:error, :invalid_options} =
               Dets.list_history(storage, "room/history", latest: true, before: "message-1")
    end

    test "reaction updates keep reaction identity and queries validate inputs", %{storage: storage} do
      reaction = reaction("message-1", "eyes", "alice")
      assert {:ok, ^reaction} = Dets.insert_reaction(storage, reaction)

      assert {:ok, ^reaction} =
               Dets.get_reaction(storage, reaction.room_id, "message-1", "eyes", reaction.actor_key)

      assert {:ok, nil} = Dets.get_reaction(storage, reaction.room_id, "message-1", "tada", reaction.actor_key)
      assert {:error, :invalid_id} = Dets.get_reaction(storage, reaction.room_id, "", "eyes", "actor")

      assert {:ok, removed} = Reaction.transition(reaction, :removed)

      assert {:error, :reaction_not_found} =
               Dets.update_reaction(storage, reaction.room_id, "message-1", "tada", reaction.actor_key, 1, removed)

      assert {:error, :invalid_reaction_update} =
               Dets.update_reaction(storage, reaction.room_id, "message-1", "eyes", reaction.actor_key, 1, %{
                 removed
                 | inserted_at: ~U[2026-11-16 09:00:00Z]
               })

      assert {:error, :invalid_reaction} =
               Dets.update_reaction(storage, reaction.room_id, "message-1", "eyes", reaction.actor_key, 1, %{
                 removed
                 | status: :gone
               })

      assert {:ok, ^removed} =
               Dets.update_reaction(storage, reaction.room_id, "message-1", "eyes", reaction.actor_key, 1, removed)

      assert {:error, :invalid_options} = Dets.list_reactions(storage, reaction.room_id, %{limit: 1})
      assert {:error, :invalid_id} = Dets.list_reactions(storage, "")
    end
  end

  describe "connections and bindings through Dets" do
    setup :start_storage

    test "connection updates keep the definition and report missing accounts", %{storage: storage} do
      declaration = ConnectionDeclaration.new!(%{account_id: "support", definition_key: "provider"})
      assert {:ok, ^declaration} = Dets.insert_connection(storage, declaration)
      assert {:ok, stopped} = ConnectionDeclaration.set_desired(declaration, :stopped)

      assert {:error, :connection_not_found} = Dets.update_connection(storage, "missing", 1, stopped)

      assert {:error, :invalid_connection_update} =
               Dets.update_connection(storage, "support", 1, %{stopped | definition_key: "other"})

      assert {:error, :invalid_connection_declaration} =
               Dets.update_connection(storage, "support", 1, %{stopped | desired: :paused})

      assert {:ok, ^stopped} = Dets.update_connection(storage, "support", 1, stopped)
      assert {:ok, ^stopped} = Dets.get_connection(storage, "support")
    end

    test "binding updates keep external identity and queries validate options", %{storage: storage} do
      binding =
        Binding.new!(%{account_id: "support", room_id: "team", external_room_id: "provider-a"})

      assert {:ok, ^binding} = Dets.insert_binding(storage, binding)
      assert {:ok, ^binding} = Dets.get_binding(storage, "support", "provider-a")
      assert {:ok, nil} = Dets.get_binding(storage, "support", "provider-missing")
      assert {:ok, disabled} = Binding.set_enabled(binding, false)

      assert {:error, :binding_not_found} =
               Dets.update_binding(storage, "support", "provider-missing", 1, disabled)

      assert {:error, :invalid_binding_update} =
               Dets.update_binding(storage, "support", "provider-a", 1, %{
                 disabled
                 | inserted_at: DateTime.add(binding.inserted_at, -60)
               })

      assert {:error, :invalid_bridge_binding} =
               Dets.update_binding(storage, "support", "provider-a", 1, %{disabled | direction: :sideways})

      assert {:ok, ^disabled} = Dets.update_binding(storage, "support", "provider-a", 1, disabled)
      assert {:error, :invalid_options} = Dets.list_bindings(storage, "support", %{limit: 1})
      assert {:error, :invalid_id} = Dets.list_bindings(storage, "")
    end
  end

  describe "Dets persistence" do
    test "history-only and mixed Commits survive a restart", %{table: table, path: path} do
      storage = start_supervised!({Dets, table: table, path: path})
      first = history("room/commit", "message-1", 1)
      second = history("room/commit", "message-2", 2)
      third = history("room/commit", "message-3", 3)
      record = room("room/commit")

      assert {:ok, [^first, ^second]} =
               Dets.commit(storage, [{:insert_history, first}, {:insert_history, second}])

      assert {:ok, [^record, ^third]} =
               Dets.commit(storage, [{:insert_room, record}, {:insert_history, third}])

      assert {:error, :history_sequence_conflict} =
               Dets.commit(storage, [{:insert_history, history("room/commit", "message-4", 1)}])

      assert :ok = stop_supervised({Dets, table})
      restored = start_supervised!({Dets, table: table, path: path})

      assert {:ok, [^first, ^second, ^third]} = Dets.list_history(restored, "room/commit")
      assert {:ok, ^record} = Dets.get_room(restored, record.id)
      assert {:ok, nil} = Dets.get_history(restored, "room/commit", "message-4")
    end

    test "a normal stop closes the table and keeps written data", %{table: table, path: path} do
      {:ok, storage} = Dets.start_link(table: table, path: path)
      work = %{id: "work-stop", account_id: "support", status: :pending}
      assert {:ok, ^work} = Dets.put_work(storage, work)

      assert :ok = GenServer.stop(storage)
      assert :dets.info(table) == :undefined

      restored = start_supervised!({Dets, table: table, path: path})
      assert {:ok, ^work} = Dets.get_work(restored, "work-stop")
    end

    test "invalid options and unreadable files fail startup", %{table: table, path: path, tmp_dir: tmp_dir} do
      Process.flag(:trap_exit, true)

      assert {:error, :invalid_storage_table} = Dets.start_link(table: nil, path: path)
      assert {:error, :invalid_storage_table} = Dets.start_link(table: "table", path: path)
      assert {:error, :invalid_storage_table} = Dets.start_link(path: path)
      assert {:error, :invalid_storage_path} = Dets.start_link(table: table, path: "")
      assert {:error, :invalid_storage_path} = Dets.start_link(table: table)
      assert {:error, {:storage_open_failed, _reason}} = Dets.start_link(table: table, path: tmp_dir)
    end

    test "a snapshot without an integer version fails closed", %{table: table, path: path} do
      write_raw(table, path, [{@snapshot_key, "6", Engine.new()}])
      Process.flag(:trap_exit, true)

      assert {:error, :invalid_storage_snapshot} = Dets.start_link(table: table, path: path)
      assert File.exists?(path)
    end

    test "a history record stored under another identity fails closed", %{table: table, path: path} do
      record = history("room/stored", "message-1", 1)

      write_raw(table, path, [
        {@snapshot_key, Dets.format_version(), Engine.new()},
        {{@history_key, "room/stored", "other-message"}, record}
      ])

      Process.flag(:trap_exit, true)
      assert {:error, :invalid_history_record} = Dets.start_link(table: table, path: path)
    end
  end

  describe "Engine snapshot restore" do
    test "rejects values that are not Engine snapshots" do
      assert {:error, :invalid_storage_snapshot} = Engine.restore(%{})
      assert {:error, :invalid_storage_snapshot} = Engine.restore(nil)
      assert {:error, :invalid_storage_snapshot} = Engine.restore(%{Engine.new() | links_local: []})
      assert {:error, :invalid_storage_snapshot} = Engine.restore(%{Engine.new() | links_external: []})

      assert {:error, :invalid_storage_snapshot} =
               Engine.restore(%{Engine.new() | links_local: %{"bad-key" => %{}}})
    end

    test "rejects two local links that claim one provider message" do
      first = link("local-1", "provider-1")
      second = link("local-2", "provider-1")
      assert {:ok, ^first, engine} = Engine.command(Engine.new(), {:put_link, first})

      local = Map.put(engine.links_local, {"support", "local-2", "provider-room"}, second)
      assert {:error, :invalid_storage_snapshot} = Engine.restore(%{engine | links_local: local})
    end

    test "rejects every catalog entry stored under a key that does not match the value" do
      record = room("room/restore")
      declaration = Declaration.new!(%{room_id: record.id, definition_key: "team"})
      membership = Membership.new!(%{room_id: record.id, member: "alice"})
      history = history(record.id, "message-1", 1)
      connection = ConnectionDeclaration.new!(%{account_id: "support", definition_key: "provider"})
      binding = Binding.new!(%{account_id: "support", room_id: record.id, external_room_id: "provider-a"})

      {:ok, _results, engine} =
        Engine.commit(Engine.new(), [
          {:insert_room, record},
          {:insert_room_declaration, declaration},
          {:insert_membership, membership},
          {:insert_history, history},
          {:insert_connection, connection},
          {:insert_binding, binding}
        ])

      assert {:ok, ^engine} = Engine.restore(engine)

      corrupt = [
        rooms: %{"room/other" => record},
        room_declarations: %{"room/other" => declaration},
        memberships: %{{record.id, "other"} => membership},
        history: %{{record.id, "other"} => history},
        connections: %{"other" => connection},
        bindings: %{{"support", "other"} => binding}
      ]

      for {field, value} <- corrupt do
        assert {:error, :invalid_storage_snapshot} = Engine.restore(Map.put(engine, field, value)),
               "expected #{field} with a mismatched key to be rejected"
      end
    end
  end

  defp start_storage(%{table: table, path: path}) do
    %{storage: start_supervised!({Dets, table: table, path: path})}
  end

  defp write_raw(table, path, objects) do
    assert {:ok, ^table} =
             :dets.open_file(table, file: String.to_charlist(path), type: :set, auto_save: :infinity)

    assert :ok = :dets.insert(table, objects)
    assert :ok = :dets.close(table)
  end

  defp link(local_id, external_id) do
    %{
      account_id: "support",
      local_message_id: local_id,
      external_room_id: "provider-room",
      external_message_id: external_id
    }
  end

  defp room(id) do
    Record.new!(%{id: id, kind: :group, name: id, inserted_at: @at, updated_at: @at})
  end

  defp reaction(message_id, value, actor) do
    Reaction.new!(%{
      room_id: "room/reactions",
      message_id: message_id,
      reaction: value,
      actor: actor,
      inserted_at: @at,
      updated_at: @at
    })
  end

  defp history(room_id, message_id, sequence) do
    signal =
      Jido.Chat.Runtime.Signal.Room.Message.new!(
        %{
          "room" => Jido.Agent.Address.new!(%{namespace: "test", id: room_id}),
          "sequence" => sequence,
          "author" => "alice",
          "message" =>
            Jido.Chat.Message.to_map(
              Jido.Chat.Message.new(%{
                id: message_id,
                room_id: room_id,
                actor: Jido.Chat.Runtime.Room.actor("alice"),
                content: [Jido.Chat.Content.text(message_id)]
              })
            ),
          "mentions" => []
        },
        id: message_id
      )

    HistoryRecord.new!(%{
      room_id: room_id,
      message_id: message_id,
      sequence: sequence,
      thread_id: nil,
      signal: signal
    })
  end
end
