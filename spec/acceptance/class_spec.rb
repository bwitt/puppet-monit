# frozen_string_literal: true

require 'spec_helper_acceptance'

describe 'monit' do
  config_file = fact('os.family') == 'Debian' ? '/etc/monit/monitrc' : '/etc/monitrc'
  config_dir = fact('os.family') == 'Debian' ? '/etc/monit/conf.d' : '/etc/monit.d'

  context 'with default parameters' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) do
        <<~PUPPET
          include monit
        PUPPET
      end
    end

    describe package('monit') do
      it { is_expected.to be_installed }
    end

    describe service('monit') do
      it { is_expected.to be_enabled }
      it { is_expected.to be_running }
    end

    describe file(config_file) do
      it { is_expected.to be_file }
      it { is_expected.to be_mode 600 }
      it { is_expected.to be_owned_by 'root' }
      its(:content) { is_expected.to match(%r{^set daemon 120$}) }
      its(:content) { is_expected.to match(%r{^set logfile /var/log/monit.log$}) }
      its(:content) { is_expected.to match(%r{^include #{Regexp.escape(config_dir)}/\*$}) }
      its(:content) { is_expected.not_to match(%r{^set httpd}) }
      its(:content) { is_expected.not_to match(%r{^set mmonit}) }
    end

    describe file(config_dir) do
      it { is_expected.to be_directory }
    end

    describe port(2812) do
      it { is_expected.not_to be_listening }
    end
  end

  context 'with httpd, alerts and mmonit configured' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) do
        <<~PUPPET
          class { 'monit':
            check_interval  => 60,
            alert_emails    => ['ops@example.com', 'dev@example.com'],
            httpd           => true,
            httpd_port      => 2813,
            httpd_address   => 'localhost',
            httpd_user      => 'admin',
            httpd_password  => 'secret',
            mmonit_address  => 'mmonit.example.com',
            mmonit_port     => 8080,
            mmonit_https    => false,
            mmonit_user     => 'collector',
            mmonit_password => 'collectorpw',
          }
        PUPPET
      end
    end

    describe service('monit') do
      it { is_expected.to be_running }
    end

    describe file(config_file) do
      its(:content) { is_expected.to match(%r{^set daemon 60$}) }
      its(:content) { is_expected.to match(%r{^set alert ops@example.com$}) }
      its(:content) { is_expected.to match(%r{^set alert dev@example.com$}) }
      its(:content) { is_expected.to match(%r{^set httpd port 2813 and\n\s+use address localhost\n\s+allow 0.0.0.0/0.0.0.0\n\s+allow admin:"secret"$}) }
      its(:content) { is_expected.to match(%r{^set mmonit http://collector:collectorpw@mmonit.example.com:8080/collector$}) }
    end

    describe port(2813) do
      it { is_expected.to be_listening.on('127.0.0.1') }
    end

    describe command('curl -s -o /dev/null -w "%{http_code}" -u admin:secret http://127.0.0.1:2813/') do
      its(:stdout) { is_expected.to eq '200' }
    end

    describe command('curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:2813/') do
      its(:stdout) { is_expected.to eq '401' }
    end
  end

  context 'with monit::check' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) do
        <<~PUPPET
          class { 'monit':
            httpd => true,
          }

          monit::check { 'hosts_file':
            content => "check file hosts_file with path /etc/hosts\\n",
          }

          file { '/tmp/monit_check_source':
            content => "check file passwd_file with path /etc/passwd\\n",
          }

          monit::check { 'passwd_file':
            source  => 'file:///tmp/monit_check_source',
            require => File['/tmp/monit_check_source'],
          }
        PUPPET
      end
    end

    describe file("#{config_dir}/hosts_file") do
      it { is_expected.to be_file }
      it { is_expected.to be_mode 644 }
      its(:content) { is_expected.to eq "check file hosts_file with path /etc/hosts\n" }
    end

    describe file("#{config_dir}/passwd_file") do
      it { is_expected.to be_file }
      its(:content) { is_expected.to eq "check file passwd_file with path /etc/passwd\n" }
    end

    describe service('monit') do
      it { is_expected.to be_running }
    end

    describe command('curl -s -u admin:monit "http://127.0.0.1:2812/_status?format=text"') do
      its(:stdout) { is_expected.to match(%r{File 'hosts_file'}) }
      its(:stdout) { is_expected.to match(%r{File 'passwd_file'}) }
    end
  end

  context 'with monit::check ensure absent' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) do
        <<~PUPPET
          include monit

          monit::check { 'hosts_file':
            ensure => absent,
          }
        PUPPET
      end
    end

    describe file("#{config_dir}/hosts_file") do
      it { is_expected.not_to exist }
    end
  end
end
