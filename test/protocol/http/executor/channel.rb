# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/executor"

describe Protocol::HTTP::Executor::Channel do
	def channel_pair
		left, right = Socket.pair(:UNIX, :STREAM, 0)
		return subject.new(left), right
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
		channel, peer = channel_pair
		data = Object.new
		maximum_frame_size = subject::MAXIMUM_FRAME_SIZE
		data.define_singleton_method(:bytesize){maximum_frame_size + 1}
		
		mock(Marshal) do |marshal|
			marshal.replace(:dump){data}
			
			expect do
				channel.write(:oversized)
			end.to raise_exception(ArgumentError, message: be =~ /too large/)
		end
	ensure
		channel&.close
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
