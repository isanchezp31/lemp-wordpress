Vagrant.configure("2") do |config|
  config.vm.box = "debian/bookworm64"
  config.vm.boot_timeout = 600

  config.vm.define "lempImanol" do |vm|
    vm.vm.hostname = "lempImanol"
    vm.vm.network "forwarded_port", guest: 80, host: 8080
    vm.vm.network "forwarded_port", guest: 443, host: 8443

    vm.vm.provider "virtualbox" do |vb|
      vb.gui = true
      vb.memory = "2048"
      vb.cpus = 1
    end

    vm.vm.provision "shell", path: "provision/lemp.sh"
    vm.vm.provision "shell", path: "provision/wordpress.sh"
    vm.vm.provision "shell", path: "provision/https.sh"
    # Descomentar la siguiente línea tras realizar el primer escaneo con WPScan:
     vm.vm.provision "shell", path: "provision/hardening.sh"
  end
end