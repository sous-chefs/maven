# frozen_string_literal: true

require 'spec_helper'

describe 'Maven controls' do
  platform 'ubuntu', '24.04'
  step_into :maven_artifact, :maven_install

  context 'with a mirror and a populated cache' do
    recipe do
      maven_artifact 'demo' do
        group_id 'org.example'
        version '1-SNAPSHOT'
        dest '/srv'
        owner 'deploy'
        mode '0640'
        executable '/opt/tools/mvn'
        local_repository '/srv/cache'
        settings_file '/etc/build settings.xml'
        global_settings_file '/etc/global.xml'
        offline true
        strict_checksums true
        batch_mode true
        environment 'LANG' => 'C'
      end
    end

    before do
      allow(File).to receive(:exist?).and_call_original
      allow(File).to receive(:exist?).with('/srv/demo-1-SNAPSHOT.jar').and_return(true)
      allow(Dir).to receive(:children).and_call_original
      allow(Dir).to receive(:children).with('/srv/cache/org/example/demo/1-SNAPSHOT')
                                      .and_return(%w(demo-1-20250101.120000-1.jar demo-1-20250101.120000-2-tests.jar demo-1-20250101.120000-10.jar))
      allow(Digest::SHA256).to receive_message_chain(:file, :hexdigest).and_return('same')
      allow_any_instance_of(Chef::Provider).to receive(:shell_out!)
    end

    it 'preserves arguments and avoids forcing updates offline' do
      expect_any_instance_of(Chef::Provider).to receive(:shell_out!) do |_, *args|
        expect(args).to include('/opt/tools/mvn', '-B', '-C', '-o', '-s', '/etc/build settings.xml', '-gs', '/etc/global.xml', '-Dmaven.repo.local=/srv/cache')
        expect(args).not_to include('-U')
        expect(args.last[:environment]).to eq('LANG' => 'C')
      end
      chef_run
    end

    it 'selects the latest matching snapshot and reconciles permissions without copying identical bytes' do
      expect(Digest::SHA256).to receive(:file).with('/srv/cache/org/example/demo/1-SNAPSHOT/demo-1-20250101.120000-10.jar').and_return(double(hexdigest: 'same'))
      is_expected.to create_file('/srv/demo-1-SNAPSHOT.jar').with(owner: 'deploy', mode: '0640')
    end
  end

  context 'with a custom installation' do
    recipe do
      maven_install 'ci' do
        link_path '/opt/bin/mvn'
        mavenrc_mode '0640'
        install_dir '/opt/Build Tools'
      end
    end
    it { is_expected.to create_link('/opt/bin/mvn').with(to: '/opt/Build Tools/bin/mvn') }
    it { is_expected.to create_file('/etc/mavenrc').with(mode: '0640', content: /Build\\ Tools/) }
  end

  context 'on removal' do
    recipe do
      maven_artifact 'demo' do
        version '1'
        dest '/srv'
        action :delete
      end
      maven_install 'ci' do
        manage_mavenrc false
        link_path '/opt/bin/mvn'
        action :remove
      end
    end
    it { is_expected.to delete_file('/srv/demo-1.jar') }
    it { is_expected.to delete_link('/opt/bin/mvn') }
    it { is_expected.not_to delete_file('/etc/mavenrc') }
  end
end
