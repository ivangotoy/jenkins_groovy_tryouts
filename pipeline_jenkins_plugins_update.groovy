// Maintenance job: pauses all other jobs, waits for running builds to finish,
// installs available plugin updates and restarts Jenkins if anything changed.
// Uses the Jenkins API directly, so it must run as a trusted (unsandboxed) job.

import java.util.concurrent.TimeUnit
import jenkins.model.Jenkins
import jenkins.model.ParameterizedJobMixIn.ParameterizedJob

// Only jobs that support disabling: setDisabled() throws on the others, and a
// throw here would lose the list of jobs already paused, leaving them disabled.
@NonCPS
List<String> disableOtherJobs(String self) {
    Jenkins.get().getAllItems(ParameterizedJob)
        .findAll { it.fullName != self && !it.disabled && it.supportsMakeDisabled() }
        .collect { job ->
            job.disabled = true
            job.fullName
        }
}

@NonCPS
void enableJobs(List<String> names) {
    names.each { name -> Jenkins.get().getItemByFullName(name, ParameterizedJob)?.setDisabled(false) }
}

@NonCPS
List<String> otherRunningBuilds(String self) {
    Jenkins.get().getAllItems(hudson.model.Job)
        .collectMany { job -> job.builds.findAll { it.building } }
        .findAll { it.externalizableId != self }
        .collect { it.fullDisplayName }
}

// Splits the available updates into the ones to install and the ones to skip.
// An update that needs a newer Jenkins core, directly or through a dependency,
// would install and then fail to load after the restart, so it is skipped.
@NonCPS
Map<String, List<String>> pendingUpdates() {
    def updates = [install: [], skip: []]
    Jenkins.get().pluginManager.plugins.each { installed ->
        def update = installed.updateInfo
        if (update == null) {
            return
        }
        if (update.isForNewerHudson() || update.isNeededDependenciesForNewerJenkins()) {
            updates.skip << "${update.displayName} ${update.version} (needs Jenkins ${update.neededDependenciesRequiredCore})".toString()
        } else {
            updates.install << installed.shortName
        }
    }
    updates
}

// Refreshes the update site metadata now, like "Check now" in the UI.
// updateAllSites() skips every site fetched within the last day, so the job
// would compare against stale data. A rejected download (bad signature, invalid
// data) comes back as an error result instead of an exception, so check it.
@NonCPS
List<String> refreshUpdateSites() {
    Jenkins.get().updateCenter.sites
        .collect { it.updateDirectlyNow() }
        .findAll { it.kind == hudson.util.FormValidation.Kind.ERROR }
        .collect { it.message }
}

// deploy() completes its Future normally even when the download or install
// fails; the outcome is only in the job status, so check it explicitly. It also
// queues missing or outdated dependencies as separate jobs (run before the
// plugin's own job on the same installer thread), so check every job it queued.
@NonCPS
String installPlugin(String shortName) {
    def updateCenter = Jenkins.get().updateCenter
    def plugin = Jenkins.get().pluginManager.getPlugin(shortName).updateInfo
    def lastJobId = updateCenter.jobs.collect { it.id }.max() ?: 0
    plugin.deploy(false).get(10, TimeUnit.MINUTES)
    def failed = updateCenter.jobs.findAll {
        it.id > lastJobId && it instanceof hudson.model.UpdateCenter.DownloadJob &&
            it.status instanceof hudson.model.UpdateCenter.DownloadJob.Failure
    }
    if (failed) {
        throw new hudson.AbortException("Installing ${plugin.displayName} ${plugin.version} failed: " +
            failed.collect { "${it.name}: ${it.status.problem}" }.join('; '))
    }
    "${plugin.displayName} -> ${plugin.version}"
}

def pausedJobs = []
def updatedPlugins = []

pipeline {
    agent { label 'ALDERLAKE' }

    options {
        timestamps()
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timeout(time: 2, unit: 'HOURS')
    }

    stages {
        stage('Pause other jobs') {
            steps {
                script {
                    pausedJobs = disableOtherJobs(env.JOB_NAME)
                    echo "Paused ${pausedJobs.size()} job(s)${pausedJobs ? ': ' + pausedJobs.join(', ') : ''}"
                }
            }
        }

        stage('Wait for running builds') {
            steps {
                script {
                    def self = currentBuild.rawBuild.externalizableId
                    waitUntil(initialRecurrencePeriod: 10000, quiet: true) {
                        def running = otherRunningBuilds(self)
                        if (running) {
                            echo "Still running: ${running.join(', ')}"
                        }
                        running.isEmpty()
                    }
                }
            }
        }

        stage('Update plugins') {
            steps {
                script {
                    def siteErrors = refreshUpdateSites()
                    if (siteErrors) {
                        error "Update site refresh failed: ${siteErrors.join('; ')}"
                    }
                    def updates = pendingUpdates()
                    if (updates.skip) {
                        echo "Skipping updates that need a newer Jenkins: ${updates.skip.join(', ')}"
                    }
                    if (!updates.install) {
                        echo 'All plugins are up to date'
                        return
                    }
                    echo "Updating: ${updates.install.join(', ')}"
                    updates.install.each { name -> updatedPlugins << installPlugin(name) }
                    echo "Installed:\n${updatedPlugins.join('\n')}"
                }
            }
        }
    }

    post {
        always {
            script {
                enableJobs(pausedJobs)
                echo "Resumed ${pausedJobs.size()} job(s)${pausedJobs ? ': ' + pausedJobs.join(', ') : ''}"
            }
        }
        success {
            script {
                if (updatedPlugins) {
                    echo 'Scheduling a safe restart to load the updated plugins'
                    Jenkins.get().safeRestart()
                }
            }
        }
    }
}
