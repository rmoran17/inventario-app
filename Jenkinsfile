// Pipeline alternativo con las mismas etapas del .gitlab-ci.yml
// Credenciales requeridas en Jenkins:
//   registry-deploy  (Username with password: usuario y token del registry)
//   ec2-ssh          (SSH Username with private key: usuario ubuntu + clave privada)
pipeline {
  agent any

  environment {
    REGISTRY      = 'registry.gitlab.com'
    IMAGEN_BASE   = 'registry.gitlab.com/USUARIO_O_GRUPO/inventario-app'
    ETIQUETA      = "${env.GIT_COMMIT ? env.GIT_COMMIT.take(8) : env.BUILD_NUMBER}"
    IMAGEN        = "${IMAGEN_BASE}:${ETIQUETA}"
    EC2_HOST      = '3.144.155.229'
    EC2_USER      = 'ubuntu'
    CONTENEDOR    = 'inventario'
    PUERTO_APP    = '5000'
  }

  options { timestamps(); disableConcurrentBuilds() }

  stages {
    stage('Checkout') { steps { checkout scm } }

    stage('Lint') {
      steps {
        sh '''
          python3 -m venv .venv
          . .venv/bin/activate
          pip install -r requirements-dev.txt
          flake8 app tests
        '''
      }
    }

    stage('Test') {
      steps {
        sh '''
          . .venv/bin/activate
          pytest -v --junitxml=report.xml
        '''
      }
      post { always { junit 'report.xml' } }
    }

    stage('Build Docker') {
      steps {
        withCredentials([usernamePassword(credentialsId: 'registry-deploy',
                         usernameVariable: 'REG_USER', passwordVariable: 'REG_PASS')]) {
          sh '''
            echo "$REG_PASS" | docker login "$REGISTRY" -u "$REG_USER" --password-stdin
            docker build -t "$IMAGEN" -t "$IMAGEN_BASE:latest" .
            docker run -d --name humo "$IMAGEN"
            sleep 8
            docker exec humo python -c "import urllib.request;print(urllib.request.urlopen('http://127.0.0.1:5000/api/status',timeout=5).read().decode())"
            docker rm -f humo
            docker push "$IMAGEN"
            docker push "$IMAGEN_BASE:latest"
          '''
        }
      }
    }

    stage('Deploy EC2') {
      when { branch 'main' }
      steps {
        sshagent(credentials: ['ec2-ssh']) {
          sh '''
            ssh -o StrictHostKeyChecking=no "$EC2_USER@$EC2_HOST" "mkdir -p ~/inventario"
            scp -o StrictHostKeyChecking=no scripts/deploy_ec2.sh "$EC2_USER@$EC2_HOST:/tmp/deploy_ec2.sh"
            ssh -o StrictHostKeyChecking=no "$EC2_USER@$EC2_HOST" \
              "IMAGEN='$IMAGEN' CONTENEDOR='$CONTENEDOR' PUERTO_APP='$PUERTO_APP' bash /tmp/deploy_ec2.sh"
            curl -fsS --retry 5 --retry-delay 5 "http://$EC2_HOST/api/status"
          '''
        }
      }
    }
  }

  post {
    success { echo "Despliegue completado: http://${EC2_HOST}/" }
    failure { echo "El pipeline falló: no se desplegó ninguna versión nueva." }
    always  { archiveArtifacts artifacts: 'report.xml', allowEmptyArchive: true }
  }
}
