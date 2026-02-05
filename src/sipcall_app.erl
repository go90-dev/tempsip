%% sipcall_app.erl - Основной модуль приложения
-module(sipcall_app).
-behaviour(application).

-export([start/2, stop/1]).

start(_StartType, _StartArgs) ->
    io:format("========================================~n"),
    io:format("   SIP CALL SERVER v1.0.0~n"),
    io:format("   Erlang/OTP ~s~n", [erlang:system_info(otp_release)]),
    io:format("========================================~n"),
    
    % Создаем ETS таблицу для хранения клиентов
    ets:new(sipcall_clients, [named_table, public, set, {write_concurrency, true}]),
    io:format("[✓] Created ETS table for clients~n"),
    
    % Запускаем HTTP сервер
    case start_http_server(8888) of
        {ok, Pid} ->
            io:format("[✓] HTTP server started (PID: ~p)~n", [Pid]),
            
            % Запускаем супервизор
            case sipcall_sup:start_link() of
                {ok, SupPid} ->
                    io:format("[✓] Supervisor started (PID: ~p)~n", [SupPid]),
                    io:format("========================================~n"),
                    io:format("Server is READY!~n"),
                    io:format("HTTP API: http://localhost:8888~n"),
                    io:format("========================================~n"),
                    {ok, SupPid};
                {error, Reason} ->
                    io:format("[✗] Supervisor error: ~p~n", [Reason]),
                    {error, Reason}
            end;
        {error, Reason} ->
            io:format("[✗] HTTP server error: ~p~n", [Reason]),
            {error, Reason}
    end.

stop(_State) ->
    io:format("========================================~n"),
    io:format("   Stopping SIP Call Server~n"),
    io:format("========================================~n"),
    ets:delete(sipcall_clients),
    ok.

%% ===================================================================
%% HTTP Server Functions
%% ===================================================================

start_http_server(Port) ->
    Pid = spawn_link(fun() -> http_server(Port) end),
    {ok, Pid}.

http_server(Port) ->
    case gen_tcp:listen(Port, [
        {reuseaddr, true},
        {active, false},
        binary,
        {packet, raw},
        {backlog, 128}
    ]) of
        {ok, ListenSocket} ->
            io:format("[HTTP] Listening on port ~p~n", [Port]),
            accept_connections(ListenSocket);
        {error, eaddrinuse} ->
            io:format("[HTTP] Port ~p is busy, trying ~p~n", [Port, Port + 1]),
            http_server(Port + 1);
        {error, Reason} ->
            io:format("[HTTP] Error starting server: ~p~n", [Reason]),
            timer:sleep(5000),
            http_server(Port)
    end.

accept_connections(ListenSocket) ->
    case gen_tcp:accept(ListenSocket) of
        {ok, Socket} ->
            spawn(fun() -> handle_request(Socket) end),
            accept_connections(ListenSocket);
        {error, closed} ->
            io:format("[HTTP] Server socket closed~n");
        {error, Reason} ->
            io:format("[HTTP] Accept error: ~p~n", [Reason]),
            accept_connections(ListenSocket)
    end.

handle_request(Socket) ->
    case gen_tcp:recv(Socket, 0, 5000) of  % 5 second timeout
        {ok, Request} ->
            Response = process_http_request(Request),
            gen_tcp:send(Socket, Response);
        {error, timeout} ->
            io:format("[HTTP] Request timeout~n");
        {error, Reason} ->
            io:format("[HTTP] Receive error: ~p~n", [Reason])
    end,
    gen_tcp:close(Socket).

process_http_request(Request) ->
    try
        Lines = binary:split(Request, <<"\r\n">>, [global, trim]),
        case Lines of
            [] -> 
                create_response(400, "Bad Request", "Empty request");
            [FirstLine | _] ->
                case parse_request_line(FirstLine) of
                    {ok, 'GET', Path, _} ->
                        handle_get_request(Path);
                    {ok, Method, _, _} ->
                        create_response(405, "Method Not Allowed", 
                            io_lib:format("Method ~s not allowed", [Method]));
                    {error, Reason} ->
                        create_response(400, "Bad Request", Reason)
                end
        end
    catch
        _:_ ->
            create_response(500, "Internal Server Error", "Server error")
    end.

parse_request_line(Line) ->
    case binary:split(Line, <<" ">>, [global, trim]) of
        [MethodBin, Path, _Version] ->
            Method = binary_to_atom(MethodBin, utf8),
            {ok, Method, Path, <<"HTTP/1.1">>};
        _ ->
            {error, "Invalid request line"}
    end.

handle_get_request(Path) ->
    case Path of
        <<"/">> ->
            Body = "SIP Call Server API\n\nAvailable endpoints:\n"
                   "GET /api/call/<userid> - Initiate a call\n"
                   "GET /health - Health check\n"
                   "GET /clients - List registered clients\n"
                   "\n"
                   "Example: curl http://localhost:8888/api/call/alice",
            create_response(200, "OK", Body);
        
        <<"/health">> ->
            create_response(200, "OK", "Server is healthy\n");
        
        <<"/clients">> ->
            Clients = ets:tab2list(sipcall_clients),
            Body = io_lib:format("Registered clients (~p):~n~p", 
                                [length(Clients), Clients]),
            create_response(200, "OK", Body);
        
        <<"/api/call/", UserId/binary>> ->
            % Извлекаем userid (убираем query parameters если есть)
            {User, _Query} = case binary:split(UserId, <<"?">>) of
                [U, Q] -> {U, Q};
                [U] -> {U, <<>>}
            end,
            
            io:format("[API] Call request for user: ~s~n", [User]),
            
            % Сохраняем в ETS с timestamp
            Timestamp = erlang:system_time(millisecond),
            true = ets:insert(sipcall_clients, {User, Timestamp}),
            
            Body = io_lib:format("Call to '~s' initiated at ~p ms\n"
                                "Total registered clients: ~p",
                                [User, Timestamp, ets:info(sipcall_clients, size)]),
            create_response(200, "OK", Body);
        
        _ ->
            create_response(404, "Not Found", 
                io_lib:format("Path '~s' not found", [Path]))
    end.

create_response(StatusCode, StatusText, Body) when is_list(Body) ->
    create_response(StatusCode, StatusText, list_to_binary(Body));
create_response(StatusCode, StatusText, Body) ->
    Headers = io_lib:format(
        "HTTP/1.1 ~p ~s\r\n"
        "Content-Type: text/plain; charset=utf-8\r\n"
        "Content-Length: ~p\r\n"
        "Connection: close\r\n"
        "Server: SIP-Call-Server/1.0\r\n"
        "\r\n",
        [StatusCode, StatusText, byte_size(Body)]
    ),
    iolist_to_binary([Headers, Body]).
