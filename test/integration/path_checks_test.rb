require "test_helper"

class PathChecksTest < ActiveSupport::TestCase
  test "each of the tunnel's addresses is tried in turn" do
    server = TCPServer.new("127.0.0.1", 0)
    check = Tracing::TunnelCheck.new(%w[ 127.0.0.1 127.0.0.2 ], port: server.local_address.ip_port)

    with_traces do
      3.times { check.check }
      rows = traces("line")
      assert_equal %w[ 127.0.0.1 127.0.0.2 127.0.0.1 ], rows.pluck("place")
      assert_equal [ nil, "Errno::ECONNREFUSED", nil ], rows.pluck("error")
      assert_equal [ "tunnel" ], rows.pluck("name").uniq
      assert_operator rows.first["ms"], :>=, 0
    end
  ensure
    server.close
  end

  test "a region whose name can't be found doesn't stop the other, and none found is a failed check" do
    with_traces do
      check = Tracing::TunnelCheck.new(%w[ nowhere.invalid 127.0.0.1 ], port: 1)
      2.times { check.check }
      Tracing::TunnelCheck.new(%w[ nowhere.invalid ], port: 1).check
      assert_equal [ "127.0.0.1", "127.0.0.1", nil ], traces("line").pluck("place")
      assert_equal %w[ Errno::ECONNREFUSED Errno::ECONNREFUSED SocketError ], traces("line").pluck("error")
    end
  end

  test "the round trip keeps its connection, says the city, and starts over after a failure" do
    connections = 0
    answers = [ "200 OK", "200 OK", "502 Bad Gateway", "200 OK" ]
    server = TCPServer.new("127.0.0.1", 0)
    Thread.new do
      loop do
        client = server.accept
        connections += 1
        while client.gets
          nil until client.gets == "\r\n"
          client.write "HTTP/1.1 #{answers.shift}\r\nCF-Ray: a71f3c92eca5c130-YVR\r\nContent-Length: 0\r\n\r\n"
        end
      end
    end
    check = Tracing::RoundTripCheck.new("127.0.0.1", port: server.local_address.ip_port, use_ssl: false)

    with_traces do
      4.times { check.check }
      rows = traces("line")
      assert_equal [ "YVR", "YVR", nil, "YVR" ], rows.pluck("detail")
      assert_equal [ nil, nil, "Net::ProtocolError", nil ], rows.pluck("error")
      assert_equal 2, connections
    end
  ensure
    server.close
  end
end
