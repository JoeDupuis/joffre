module Tracing
  class TunnelCheck < RepeatedCheck
    HOSTS = %w[ region1.v2.argotunnel.com region2.v2.argotunnel.com ].freeze
    PORT = 7844
    TIMEOUT = 4

    def initialize(hosts = HOSTS, port: PORT)
      @hosts = hosts
      @port = port
      @addresses = []
    end

    def check
      time = Time.now
      row = timed { look_up } if @addresses.empty?
      address = @addresses.shift
      row = timed { address.connect(timeout: TIMEOUT).close } if address
      Tracing.note("line", "tunnel", time:, place: address&.ip_address, **row)
    end

    private

    def look_up
      found = @hosts.map { |host| timed { Addrinfo.getaddrinfo(host, @port, :INET, :STREAM) } }
      lists = found.pluck(:detail).compact
      raise SocketError, "No address" if lists.empty?

      longest, *others = lists.sort_by { |list| -list.size }
      @addresses = longest.zip(*others).flatten.compact
      nil
    end
  end
end
