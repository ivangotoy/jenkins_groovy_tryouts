// Shallow clone of one branch of url into the current directory, without tags.
def call(String url, String branch) {
    checkout scmGit(branches: [[name: branch]],
                    extensions: [cloneOption(depth: 1, noTags: true, shallow: true)],
                    userRemoteConfigs: [[url: url]])
}
