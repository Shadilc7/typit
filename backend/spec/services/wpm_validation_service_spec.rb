require 'rails_helper'

RSpec.describe WpmValidationService do
  let(:result) { FactoryBot.build(:typing_result) }
  let(:finish) { Time.current }

  def validate(started_at: finish - 60)
    described_class.new(result, started_at: started_at, finished_at: finish).validate!
  end

  it 'uses server time even when the client claims a different duration' do
    result.time_taken_seconds = 0.1
    validate
    expect(result.wpm).to eq(20)
    expect(result.time_taken_seconds).to eq(60)
  end

  it 'rejects incomplete snippets' do
    result.correct_chars = 0
    expect { validate }.to raise_error(described_class::InvalidResult)
  end

  it 'rejects impossible accuracy' do
    result.total_keystrokes = 1
    expect { validate }.to raise_error(described_class::InvalidResult)
  end

  it 'rejects speeds over 250 WPM' do
    expect { validate(started_at: finish - 1) }.to raise_error(described_class::InvalidResult, /250/)
  end

  it 'rejects missing or fractional counters' do
    [nil, -1, 1.5, '100'].each do |value|
      result.total_keystrokes = value
      expect { validate }.to raise_error(described_class::InvalidResult)
    end
  end

  it 'rejects future start timestamps' do
    expect { validate(started_at: finish + 1) }.to raise_error(described_class::InvalidResult)
  end
end
