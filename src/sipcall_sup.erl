%% sipcall_sup.erl - Супервизор
-module(sipcall_sup).
-behaviour(supervisor).

-export([start_link/0, init/1]).

start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

init([]) ->
    SupFlags = #{
        strategy => one_for_one,
        intensity => 10,     % Максимум 10 рестартов
        period => 60         % в течение 60 секунд
    },
    
    % Пока нет дочерних процессов
    ChildSpecs = [],
    
    {ok, {SupFlags, ChildSpecs}}.
