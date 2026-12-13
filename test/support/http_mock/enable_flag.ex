defmodule AoC.Test.HTTPMock.EnableFlag do
  @moduledoc false

  use GenServer

  def start_link(_) do
    GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  end

  def disable(pid) do
    GenServer.call(__MODULE__, {:disable, pid})
  end

  @impl true
  def init(state) do
    {:ok, state}
  end

  @impl true
  def handle_call({:enabled?, pid}, _from, disabled) do
    {:reply, not Map.has_key?(disabled, pid), disabled}
  end

  def handle_call({:disable, pid}, _from, disabled) do
    ref = Process.monitor(pid)
    {:reply, :ok, Map.put(disabled, pid, ref)}
  end

  @impl true
  def handle_info({:DOWN, _ref, :process, pid, _reason}, disabled) do
    {:noreply, Map.delete(disabled, pid)}
  end
end
