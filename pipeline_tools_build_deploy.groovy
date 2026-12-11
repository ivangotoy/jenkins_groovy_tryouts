// Builds pinned releases of UPX, GoReleaser and Trivy and installs
// them into /usr/local/bin on the build agent. UPX is built first because the
// Go binaries are compressed with it.

@Library('jenkins_groovy_tryouts') _

pipeline {
    agent { label 'ryzen9' }

    options {
        timestamps()
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timeout(time: 1, unit: 'HOURS')
    }

    environment {
        PATH = "/usr/local/go/bin:${env.PATH}"
        GOOS = 'linux'
        GOARCH = 'amd64'
        GOAMD64 = 'v3'
        GOFLAGS = '-trimpath -pgo=auto'
        LC_ALL = 'C'
    }

    stages {
        stage('Checkout') {
            parallel {
                stage('upx')        { steps { dir('upx') { pinnedCheckout('https://github.com/upx/upx.git', 'v5.3.1', '19d7042e774bf70860c266a5770dc2f9b6729dac') } } }
                stage('goreleaser') { steps { dir('goreleaser') { pinnedCheckout('https://github.com/goreleaser/goreleaser.git', 'v2.20.6', '2d96a9c89438b9655b82562b95d986f40caee54c') } } }
                stage('trivy')      { steps { dir('trivy') { pinnedCheckout('https://github.com/aquasecurity/trivy.git', 'v0.77.0', '4443afacf0ed5869ea54462418ba06d9aaecdc0d') } } }
            }
        }

        stage('Build UPX') {
            steps {
                dir('upx') {
                    sh '''
                        git submodule update --init --depth 1
                        make build/release -j"$(nproc)"
                        strip -s build/release/upx
                        build/release/upx -9 -q build/release/upx
                        sudo install -m 0755 build/release/upx /usr/local/bin/upx
                    '''
                }
            }
        }

        stage('Build Go tools') {
            parallel {
                stage('GoReleaser') {
                    steps {
                        dir('goreleaser') {
                            sh '''
                                go build -ldflags="-s -w" -o goreleaser .
                                upx -9 -q goreleaser
                                sudo install -m 0755 goreleaser /usr/local/bin/goreleaser
                            '''
                        }
                    }
                }
                stage('Trivy') {
                    steps {
                        dir('trivy') {
                            // Trivy reports the version in app.ver ("dev" when unset), so stamp
                            // the release tag like Trivy's own release build does.
                            sh '''
                                version=$(git describe --tags --exact-match)
                                go build -ldflags="-s -w -X github.com/aquasecurity/trivy/pkg/version/app.ver=${version#v}" -o trivy ./cmd/trivy
                                upx -9 -q trivy
                                sudo install -m 0755 trivy /usr/local/bin/trivy
                            '''
                        }
                    }
                }
            }
        }
    }

    post {
        always {
            cleanWs(deleteDirs: true, disableDeferredWipeout: true)
        }
    }
}
