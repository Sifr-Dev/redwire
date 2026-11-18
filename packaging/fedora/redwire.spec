# Built from the v0.1.1 tag tarball:
#   SHA256 (redwire-0.1.1.tar.gz) = fa55158381514f363b3271c217371323046a2a66df55ed8fd22ac371625ad83b
%global debug_package %{nil}

Name:           redwire
Version:        0.1.1
Release:        1%{?dist}
Summary:        Bounded RESP2 key-value server and command line client
License:        MIT
URL:            https://github.com/Sifr-Dev/redwire
Source0:        %{url}/archive/refs/tags/v%{version}.tar.gz#/%{name}-%{version}.tar.gz
BuildRequires:  golang >= 1.26

%description
redwire is a small key-value server written in Go. It stores strings in
memory and writes a full, CRC-32 checked snapshot to disk before it
acknowledges a mutation, so an acknowledged write survives a restart.

Limits on key count, live memory, active connections and request size are
explicit, enforced and configurable on the command line. The same binary
carries a one-shot and interactive client for the nine supported commands.

redwire speaks a subset of RESP2, not Redis: there is no authentication, no
TLS and no ACLs, and the server must not be exposed to an untrusted network.

%prep
%autosetup -n redwire-%{version}

%build
export GOTOOLCHAIN=local
export GOFLAGS=-mod=mod
export CGO_ENABLED=0
go build -trimpath -buildvcs=false -o bin/redwire ./cmd/redwire

%check
go test ./...

%install
install -Dpm 0755 bin/redwire %{buildroot}%{_bindir}/redwire

%files
%{_bindir}/redwire
%license LICENSE
%doc README.md

%changelog
* Thu Dec 03 2026 Mohamed Salahy <264395179+mohamedsalahi@users.noreply.github.com> - 0.1.1-1
- Initial Fedora packaging of the 0.1.1 tag
- Build the bounded RESP2 server and CLI as one static binary
