# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/executor"

describe Protocol::HTTP::Executor::Channel do
	class OversizedCodec
		def dump(message)
			return Data.new
		end
		
		class Data
			def bytesize
				return Protocol::HTTP::Executor::Channel::MAXIMUM_FRAME_SIZE + 1
			end
		end
	end
	
	def channel_pair(codec = Protocol::HTTP::Executor::Codec::MessagePack)
		left, right = Socket.pair(:UNIX, :STREAM, 0)
		return subject.new(left, codec), right
	end
	
	it "reports whether both directions are closed" do
		channel, peer = channel_pair
		
		expect(channel).not.to be(:closed?)
		channel.close_read
		expect(channel).not.to be(:closed?)
		channel.close_write
		expect(channel).to be(:closed?)
	ensure
		channel&.close
		peer&.close
	end
	
	it "rejects oversized outgoing frames" do
		channel, peer = channel_pair(OversizedCodec)
		
		expect do
			channel.write(:oversized)
		end.to raise_exception(ArgumentError, message: be =~ /too large/)
	ensure
		channel&.close
		peer&.close
	end
	
	it "preserves protocol message types and values" do
		channel, peer = channel_pair
		remote = subject.new(peer)
		message = [:response, {status: 200, peer: Addrinfo.tcp("127.0.0.1", 443), body: "\x00\xFF".b}]
		
		channel.write(*message)
		
		type, payload = remote.read
		expect(type).to be == :response
		expect(payload[:status]).to be == 200
		expect(payload[:body]).to be == "\x00\xFF".b
		expect(payload[:peer].to_sockaddr).to be == message.last[:peer].to_sockaddr
		expect(payload[:peer].socktype).to be == message.last[:peer].socktype
		expect(payload[:peer].protocol).to be == message.last[:peer].protocol
	ensure
		channel&.close
		remote&.close
		peer&.close
	end
	
	it "rejects oversized incoming frames" do
		channel, peer = channel_pair
		peer.write([subject::MAXIMUM_FRAME_SIZE + 1].pack(subject::HEADER_FORMAT))
		
		expect do
			channel.read
		end.to raise_exception(Protocol::HTTP::Executor::ClosedError, message: be =~ /Invalid frame size/)
	ensure
		channel&.close
		peer&.close
	end
	
	it "reports a truncated incoming frame" do
		channel, peer = channel_pair
		peer.write([4].pack(subject::HEADER_FORMAT) << "xx")
		peer.close_write
		
		expect do
			channel.read
		end.to raise_exception(Protocol::HTTP::Executor::ClosedError)
	ensure
		channel&.close
		peer&.close
	end
	
	it "reports an outgoing socket error" do
		channel, peer = channel_pair
		peer.close
		
		expect do
			channel.write(:message)
		end.to raise_exception(Protocol::HTTP::Executor::ClosedError)
	ensure
		channel&.close
	end
end
