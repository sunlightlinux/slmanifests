// The offline checks of slmanifests on Sunlight, run by the Jenkins
// Organization Folder of sunlightlinux on every branch and pull request of
// this repository that carries this file.
//
// It runs the job "default.xml and the README agree" of
// .github/workflows/check-manifest.yml: .github/scripts/check-manifest.sh
// with no argument. The sync job (--sync, a real `repo sync` of every
// project) stays on GitHub only: the agents have no `repo`.
//
// The agent needs git, python3 and xmllint.

// Tells ntfy how a run ended. The topic is the secret, so the whole URL
// (https://ntfy.sh/<topic>) is the Jenkins credential "ntfy-url", a secret
// text. Without the credential, or when the message cannot be sent, the
// log says so and the result of the run stays what it was.
def ntfy(String what, String priority, String tags) {
    try {
        withCredentials([string(credentialsId: 'ntfy-url', variable: 'NTFY_URL')]) {
            withEnv(["NTFY_WHAT=${what}", "NTFY_PRIORITY=${priority}", "NTFY_TAGS=${tags}"]) {
                sh '''
                    curl -fsS -m 15 -o /dev/null \
                        -H "Title: $JOB_NAME #$BUILD_NUMBER $NTFY_WHAT" \
                        -H "Priority: $NTFY_PRIORITY" -H "Tags: $NTFY_TAGS" \
                        -H "Click: $BUILD_URL" \
                        -d "$BUILD_URL" "$NTFY_URL"
                '''
            }
        }
    } catch (err) {
        echo "ntfy: not sent (${err})"
    }
}

pipeline {
    // Either build machine: nothing here touches the slpkgs trees.
    agent { label 'sunlight || sunlight2' }

    options {
        timestamps()
        timeout(time: 10, unit: 'MINUTES')
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '50'))
    }

    stages {
        stage('default.xml is well formed') {
            steps {
                sh 'xmllint --noout default.xml'
            }
        }

        stage('default.xml and the README agree') {
            steps {
                sh '.github/scripts/check-manifest.sh'
            }
        }
    }

    // A message when a run fails, and one when the next good run follows it.
    post {
        failure {
            script { ntfy('failed', 'high', 'x') }
        }
        fixed {
            script { ntfy('is fixed', 'default', 'white_check_mark') }
        }
    }
}
