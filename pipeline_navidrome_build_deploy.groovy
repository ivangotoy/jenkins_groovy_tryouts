// Builds a pinned Navidrome release as an x86-64-v3 binary and installs it on the router.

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
        GOAMD64 = 'v3'
        GOFLAGS = '-trimpath -pgo=auto'
        DEPLOY_TARGET = 'jenkins-deploy@router:/mnt/sda1/Music/'
    }

    stages {
        stage('Checkout') {
            steps {
                dir('navidrome') {
                    pinnedCheckout('https://github.com/navidrome/navidrome.git', 'v0.65.0', 'b2debbb31c4c75cfede0c9f757c1abd03de476d4')
                }
            }
        }

        stage('Build') {
            steps {
                dir('navidrome') {
                    sh '''
                        make setup
                        make build
                        upx -9 -q navidrome
                    '''
                }
            }
        }

        stage('Deploy') {
            steps {
                dir('navidrome') {
                    sh 'rsync -az navidrome "${DEPLOY_TARGET}"'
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
