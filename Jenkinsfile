#!/usr/bin/env groovy

node {
  checkout scm
  withCredentials([
    usernamePassword(
      credentialsId: 'dockerhub',
      usernameVariable: 'DOCKER_HUB_USER',
      passwordVariable: 'DOCKER_HUB_PASSWORD'),
    ]) {

    stage("Docker login") {
        sh """
        ## Login to Docker Repo ##
        docker login -u $DOCKER_HUB_USER -p $DOCKER_HUB_PASSWORD
        """
    }

    // Create a buildx builder container
    stage("Create Buildx Builder") {
        sh """
        ## Create buildx builder if not exists
        docker buildx inspect mbuilder 2>&1 > /dev/null || docker buildx create --name mbuilder
        docker buildx use mbuilder
        """
    }

    stage("Build amd64 image") {
        sh """
        docker buildx build --platform linux/amd64 --push -t vixns/drupal-nginx:$BRANCH_NAME .
        """
    }
  }
}
