# frozen_string_literal: true

require 'spec_helper_acceptance'

describe 'monit with httpd enabled' do
  it_behaves_like 'an idempotent resource' do
    let(:manifest) do
      <<~PUPPET
        class { 'monit':
          httpd => true,
        }
      PUPPET
    end
  end

  # monit summary connects to localhost, which may resolve to ::1
  describe command('monit summary') do
    its(:exit_status) { is_expected.to eq 0 }
    its(:stdout) { is_expected.to match(%r{Monit .* uptime}) }
  end
end
