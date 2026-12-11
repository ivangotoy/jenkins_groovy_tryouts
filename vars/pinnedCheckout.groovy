// Clones one tag of url into the current directory and fails unless the tag
// points at the expected commit, so a moved or replaced tag never gets built.
// Needs an empty current directory. To move a pin, read the commit with
// git ls-remote <url> refs/tags/<tag> 'refs/tags/<tag>^{}'
// and take the ^{} line when there is one (annotated tag).
def call(String url, String tag, String commit) {
    withEnv(["PIN_URL=${url}", "PIN_TAG=${tag}", "PIN_COMMIT=${commit}"]) {
        sh '''
            git clone --quiet --depth 1 --branch "${PIN_TAG}" -c advice.detachedHead=false "${PIN_URL}" .
            actual=$(git rev-parse HEAD)
            if [ "${actual}" != "${PIN_COMMIT}" ]; then
                echo "${PIN_URL} ${PIN_TAG} is ${actual}, expected ${PIN_COMMIT}" >&2
                exit 1
            fi
        '''
    }
}
